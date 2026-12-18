# frozen_string_literal: true

# name: discourse-self-anonymize
# about: Let members irreversibly anonymize their own account.
# version: 0.7.0
# authors: Buggenbrood
# url: https://github.com/Buggenbrood/discourse-self-anonymize

# self_anonymize_enabled controls new requests only. Registering it as the
# plugin-wide switch would remove the profile and cancellation UI from Discourse.
register_svg_icon "user-secret"
register_svg_icon "circle-info"
register_asset "stylesheets/self-anonymize.scss"

after_initialize do
  module ::DiscourseSelfAnonymize
    # Give the native plugin list the same switch as the settings page.
    # Plugin::Instance must stay loaded for pending requests and cancellation.
    module AdminToggle
      def enabled_setting
        return super unless object.name == "discourse-self-anonymize"
        :self_anonymize_enabled
      end

      def enabled
        return super unless object.name == "discourse-self-anonymize"
        SiteSetting.self_anonymize_enabled
      end
    end

    def self.can_request?(user)
      SiteSetting.self_anonymize_enabled && user && user.id.positive? && user.active? &&
        !user.staged? && !user.staff? && !user.suspended? && !user.silenced? &&
        !user.is_impersonating && !user.anonymous_shadow? &&
        !user.email.to_s.end_with?(UserAnonymizer::EMAIL_SUFFIX)
    end

    STORE = PluginStore.new("self-anonymize-pending")

    def self.notify_change(id)
      DB.after_commit { MessageBus.publish("/self-anonymization/#{id}", {}, user_ids: [id]) }
    end

    class NoticeMailer < ActionMailer::Base
      include Email::BuildEmailHelper

      def starting(user)
        build_email(user.email, template: "self_anonymize_starting", recipient_user: user)
      end

      def scheduled(user, deadline)
        build_email(
          user.email,
          template: "self_anonymize_notice",
          recipient_user: user,
          deadline: deadline.utc.strftime("%Y-%m-%d %H:%M:%S UTC"),
          account_url: "#{Discourse.base_url}/my/preferences/account",
        )
      end
    end

    def self.send_final_notice(user)
      # Isolate mail/logging errors without rolling back the credential transaction.
      User.transaction(requires_new: true) do
        I18n.with_locale(user.effective_locale) do
          mail = NoticeMailer.starting(user)
          Email::Sender.new(mail, :self_anonymize_starting, user).send
        end
      end
    rescue StandardError => e
      Rails.logger.warn("Self-anonymization notice failed (#{e.class})")
    end

    def self.anonymize!(user)
      send_final_notice(user)
      UserAnonymizer.new(user, user, anonymize_ip: "0.0.0.0").make_anonymous ||
        raise(ActiveRecord::RecordNotSaved)
      user.revoke_family_sessions!
    end

    class CountsController < ::Admin::AdminController
      def show
        # The store has one entry per user ID. Ignore orphaned entries left
        # behind when an account was deleted before its job ran.
        ids = PluginStoreRow.where(plugin_name: STORE.plugin_name).select("key::bigint")
        render json: { count: User.where(id: ids).count }
      end
    end

    class AccountsController < ::ApplicationController
      # Only creation is gated by the switch. Members must still be able
      # to inspect and withdraw requests accepted before it was turned off.
      requires_login
      before_action :require_own_session

      def show
        render json: status_json
      end

      def create
        with_account do |identity|
          raise Discourse::InvalidAccess unless DiscourseSelfAnonymize.can_request?(identity)
          unless request.request_parameters["confirmation"] == identity.username
            render json: failed_json, status: :unprocessable_content
            next
          end

          # A previously scheduled request always keeps its cancellation window.
          if STORE.get(identity.id.to_s)
            render json: status_json
            next
          end

          # A dialog opened before a settings change must never authorize an
          # immediate action when the member was promised a waiting period.
          mode = request.request_parameters.fetch("mode", "delayed")
          expected = SiteSetting.self_anonymize_delay_enabled ? "delayed" : "immediate"
          if mode != expected
            render json: failed_json, status: :conflict
          elsif mode == "immediate"
            DiscourseSelfAnonymize.anonymize!(identity)
          else
            schedule(identity)
            render json: status_json
          end
        end

        return if performed?
        log_off_user
        render json: { anonymized: true }
      end

      def destroy
        with_account do |identity|
          STORE.remove(identity.id.to_s)
          DiscourseSelfAnonymize.notify_change(identity.id)
          render json: status_json
        end
      end

      private

      def schedule(identity)
        RateLimiter.new(nil, "self-anonymize-#{identity.id}", 3, 1.hour).performed!
        deadline = Time.at(SiteSetting.self_anonymize_delay_hours.hours.from_now.to_f.ceil).utc
        token = SecureRandom.uuid
        unless STORE.set(identity.id.to_s, { token: token, deadline: deadline.to_i })
          raise ActiveRecord::RecordNotSaved
        end
        Jobs.enqueue_at(deadline, :finish_self_anonymization, user_id: identity.id, token: token)
        Jobs.enqueue(:self_anonymization_notice, user_id: identity.id, token: token)
        DiscourseSelfAnonymize.notify_change(identity.id)
      end

      def status_json
        pending = STORE.get(current_user.id.to_s)
        { deadline: pending&.fetch(:deadline), now: Time.now.to_f }
      end

      def require_own_session
        raise Discourse::InvalidAccess if is_api? || is_user_api? || current_user.is_impersonating
      end

      def with_account
        current_user.with_credential_lock do |identity|
          raise Discourse::InvalidAccess unless identity&.id == current_user.id
          yield identity
        end
      end
    end
  end

  class ::Jobs::SelfAnonymizationNotice < ::Jobs::Base
    def execute(args)
      pending = DiscourseSelfAnonymize::STORE.get(args[:user_id].to_s)
      return unless pending && pending[:token] == args[:token]
      return if pending[:deadline] <= Time.now.to_i

      user = User.find_by(id: args[:user_id])
      return unless user

      I18n.with_locale(user.effective_locale) do
        mail = DiscourseSelfAnonymize::NoticeMailer.scheduled(user, Time.at(pending[:deadline]))
        Email::Sender.new(mail, :self_anonymize_notice, user).send
      end
    end
  end

  class ::Jobs::FinishSelfAnonymization < ::Jobs::Base
    def execute(args)
      store = DiscourseSelfAnonymize::STORE
      key = args[:user_id].to_s
      user = User.find_by(id: args[:user_id])
      return store.remove(key) unless user

      # Cancellation and execution take the same lock. Stale jobs cannot
      # act on a later request, even if its deadline has already passed.
      user.with_credential_lock do |identity|
        pending = store.get(key)
        next unless pending && pending[:token] == args[:token]
        next if Time.now.to_i < pending[:deadline]

        # Eligibility was established at confirmation. Later moderation, role
        # and settings changes cannot revoke the member's decision.
        next unless identity&.id == user.id
        unless identity.email.to_s.end_with?(UserAnonymizer::EMAIL_SUFFIX)
          DiscourseSelfAnonymize.anonymize!(identity)
        end
        store.remove(key)
        DiscourseSelfAnonymize.notify_change(user.id)
      end
    end
  end

  %i[user admin_detailed_user].each do |serializer|
    add_to_serializer(
      serializer,
      :self_anonymization_deadline,
      include_condition: -> { scope&.is_staff? && !scope.user.is_impersonating },
    ) { DiscourseSelfAnonymize::STORE.get(object.id.to_s)&.fetch(:deadline) }
  end

  add_to_serializer(:current_user, :can_self_anonymize) do
    DiscourseSelfAnonymize.can_request?(object)
  end

  add_to_serializer(
    :current_user,
    :self_anonymization_pending,
    include_condition: -> { !object.is_impersonating },
  ) do
    pending = DiscourseSelfAnonymize::STORE.get(object.id.to_s)
    { deadline: pending[:deadline], now: Time.now.to_f } if pending
  end

  reloadable_patch { ::AdminPluginSerializer.prepend(DiscourseSelfAnonymize::AdminToggle) }

  Discourse::Application.routes.prepend do
    get "/admin/self-anonymize/pending-count" => "discourse_self_anonymize/counts#show"
    get "/self-anonymize" => "discourse_self_anonymize/accounts#show"
    delete "/self-anonymize" => "discourse_self_anonymize/accounts#destroy"
    post "/self-anonymize" => "discourse_self_anonymize/accounts#create"
  end
end
