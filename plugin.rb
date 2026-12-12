# frozen_string_literal: true

# name: discourse-self-anonymize
# about: Let members irreversibly anonymize their own account.
# version: 0.4.1
# authors: Buggenbrood
# url: https://github.com/Buggenbrood/discourse-self-anonymize

enabled_site_setting :self_anonymize_enabled
register_svg_icon "user-secret"
register_asset "stylesheets/self-anonymize.scss"

after_initialize do
  module ::DiscourseSelfAnonymize
    def self.allowed?(user)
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

    class AccountsController < ::ApplicationController
      requires_plugin "discourse-self-anonymize"
      requires_login
      before_action :require_own_session

      def show
        render json: status_json
      end

      def create
        with_account do |identity|
          raise Discourse::InvalidAccess unless DiscourseSelfAnonymize.allowed?(identity)
          unless request.request_parameters["confirmation"] == identity.username
            render json: failed_json, status: :unprocessable_content
            next
          end

          unless STORE.get(identity.id.to_s)
            RateLimiter.new(nil, "self-anonymize-#{identity.id}", 3, 1.hour).performed!
            deadline = Time.at(SiteSetting.self_anonymize_delay_hours.hours.from_now.to_f.ceil).utc
            token = SecureRandom.uuid
            unless STORE.set(identity.id.to_s, { token: token, deadline: deadline.to_i })
              raise ActiveRecord::RecordNotSaved
            end
            Jobs.enqueue_at(
              deadline,
              :finish_self_anonymization,
              user_id: identity.id,
              token: token,
            )
            Jobs.enqueue(:self_anonymization_notice, user_id: identity.id, token: token)
            DiscourseSelfAnonymize.notify_change(identity.id)
          end
          render json: status_json
        end
      end

      def destroy
        with_account do |identity|
          STORE.remove(identity.id.to_s)
          DiscourseSelfAnonymize.notify_change(identity.id)
          render json: status_json
        end
      end

      private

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
      return unless SiteSetting.self_anonymize_enabled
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

        if identity&.id == user.id && DiscourseSelfAnonymize.allowed?(identity)
          UserAnonymizer.new(identity, identity, anonymize_ip: "0.0.0.0").make_anonymous ||
            raise(ActiveRecord::RecordNotSaved)
          identity.revoke_family_sessions!
        end
        store.remove(key)
        DiscourseSelfAnonymize.notify_change(user.id)
      end
    end
  end

  on_enabled_change do |_old, enabled|
    unless enabled
      PluginStoreRow.where(plugin_name: DiscourseSelfAnonymize::STORE.plugin_name).delete_all
    end
  end

  add_to_serializer(:current_user, :can_self_anonymize) { DiscourseSelfAnonymize.allowed?(object) }

  add_to_serializer(:current_user, :self_anonymization_pending) do
    pending = DiscourseSelfAnonymize::STORE.get(object.id.to_s)
    { deadline: pending[:deadline], now: Time.now.to_f } if pending
  end

  Discourse::Application.routes.prepend do
    get "/self-anonymize" => "discourse_self_anonymize/accounts#show"
    delete "/self-anonymize" => "discourse_self_anonymize/accounts#destroy"
    post "/self-anonymize" => "discourse_self_anonymize/accounts#create"
  end
end
