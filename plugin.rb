# frozen_string_literal: true

# name: discourse-self-anonymize
# about: Let members irreversibly anonymize their own account.
# version: 0.3.1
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

    class AccountsController < ::ApplicationController
      requires_plugin "discourse-self-anonymize"
      requires_login

      def create
        raise Discourse::InvalidAccess if is_api? || is_user_api? || current_user.is_impersonating

        current_user.with_credential_lock do |identity|
          unless identity&.id == current_user.id && DiscourseSelfAnonymize.allowed?(identity)
            raise Discourse::InvalidAccess
          end

          unless request.request_parameters["confirmation"] == identity.username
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
    end
  end

  add_to_serializer(:current_user, :can_self_anonymize) { DiscourseSelfAnonymize.allowed?(object) }

  Discourse::Application.routes.prepend do
    post "/self-anonymize" => "discourse_self_anonymize/accounts#create"
  end
end
