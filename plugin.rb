# frozen_string_literal: true

# name: discourse-self-anonymize
# about: Let members irreversibly anonymize their own account.
# version: 0.5.0
# authors: Buggenbrood
# url: https://github.com/Buggenbrood/discourse-self-anonymize

enabled_site_setting :self_anonymize_enabled
register_svg_icon "user-secret"
register_asset "stylesheets/self-anonymize.scss"

after_initialize do
  require_relative "lib/discourse_self_anonymize/email_code"

  module ::DiscourseSelfAnonymize
    def self.allowed?(user)
      SiteSetting.self_anonymize_enabled && user && user.id.positive? && user.active? &&
        !user.staged? && !user.staff? && !user.suspended? && !user.silenced? &&
        !user.is_impersonating && !user.anonymous_shadow? && method_available?(user) &&
        !user.email.to_s.end_with?(UserAnonymizer::EMAIL_SUFFIX)
    end

    def self.method_available?(user)
      case SiteSetting.self_anonymize_method
      when "username"
        true
      when "password"
        SiteSetting.enable_local_logins && !SiteSetting.enable_discourse_connect &&
          user.has_password? && user.user_password.password_expired_at.nil?
      when "email"
        user.email.present? && user.email_confirmed? && SiteSetting.disable_emails == "no"
      else
        false
      end
    end

    class AccountsController < ::ApplicationController
      requires_plugin "discourse-self-anonymize"
      requires_login

      def send_code
        challenge, args =
          with_account do |identity|
            raise Discourse::InvalidAccess unless SiteSetting.self_anonymize_method == "email"
            challenge = EmailCode.new(request, identity)
            [challenge, challenge.issue]
          end

        if challenge.deliver(*args)
          render json: success_json
        else
          render json: failed_json, status: :service_unavailable
        end
      end

      def create
        with_account do |identity|
          unless confirmed?(identity)
            render json: failed_json, status: :unprocessable_content
            next
          end

          UserAnonymizer.new(identity, identity, anonymize_ip: "0.0.0.0").make_anonymous ||
            raise(ActiveRecord::RecordNotSaved)
          identity.revoke_family_sessions!
        end

        return if performed?

        log_off_user
        render json: success_json
      end

      private

      def with_account
        raise Discourse::InvalidAccess if is_api? || is_user_api? || current_user.is_impersonating

        current_user.with_credential_lock do |identity|
          unless identity&.id == current_user.id && DiscourseSelfAnonymize.allowed?(identity)
            raise Discourse::InvalidAccess
          end
          yield identity
        end
      end

      def confirmed?(identity)
        body = request.request_parameters
        case SiteSetting.self_anonymize_method
        when "username"
          body["username"] == identity.username
        when "email"
          EmailCode.new(request, identity).consume(body["verification_code"])
        when "password"
          RateLimiter.new(nil, "self-anonymize-#{identity.id}", 5, 10.minutes).performed!
          password = body["password"]
          password.is_a?(String) && password.present? &&
            password.size <= UserPassword::MAX_PASSWORD_LENGTH &&
            identity.confirm_password?(password)
        else
          false
        end
      end
    end
  end

  add_to_serializer(:current_user, :can_self_anonymize) { DiscourseSelfAnonymize.allowed?(object) }

  Discourse::Application.routes.prepend do
    post "/self-anonymize/code" => "discourse_self_anonymize/accounts#send_code"
    post "/self-anonymize" => "discourse_self_anonymize/accounts#create"
  end
end
