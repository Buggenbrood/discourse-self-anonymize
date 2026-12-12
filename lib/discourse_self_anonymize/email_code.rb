# frozen_string_literal: true

module DiscourseSelfAnonymize
  class CodeMailer < ActionMailer::Base
    include Email::BuildEmailHelper

    def confirmation(user, code, minutes)
      build_email(
        user.email,
        template: "self_anonymize_mail",
        recipient_user: user,
        code: code,
        minutes: minutes,
      )
    end
  end

  class EmailCode
    def initialize(request, user)
      token = Auth::SessionConfirmation.browser_token(request, user)
      raise Discourse::InvalidAccess unless token

      @user = user
      @key = "self-anonymize:#{user.id}"
      @binding = [@key, token.id, user.email]
    end

    # Issuing and consuming a challenge are serialized by the user's credential lock.
    def issue
      RateLimiter.new(nil, "#{@key}:send", 1, SiteSetting.self_anonymize_resend_seconds).performed!
      RateLimiter.new(nil, "#{@key}:hour", 6, 1.hour).performed!
      minutes = SiteSetting.self_anonymize_code_minutes
      code = SecureRandom.random_number(1_000_000).to_s.rjust(6, "0")
      expires = minutes.minutes.from_now.to_i
      Discourse.redis.setex(@key, minutes.minutes.to_i, [digest(code), expires, 0].to_json)
      [code, minutes]
    end

    def deliver(code, minutes)
      mail = CodeMailer.confirmation(@user, code, minutes)
      Email::Sender.new(mail, :self_anonymize_mail, @user).send.is_a?(EmailLog)
    end

    def consume(code)
      data = Discourse.redis.get(@key)
      return false unless data
      expected, expires, failures = JSON.parse(data)
      remaining = expires - Time.now.to_i
      limit = SiteSetting.self_anonymize_code_attempts
      valid =
        remaining.positive? && failures < limit && code.is_a?(String) &&
          code.match?(/\A[0-9]{6}\z/) &&
          ActiveSupport::SecurityUtils.secure_compare(expected, digest(code))

      if valid || remaining <= 0 || failures + 1 >= limit
        Discourse.redis.del(@key)
      else
        Discourse.redis.setex(@key, remaining, [expected, expires, failures + 1].to_json)
      end
      valid
    end

    private

    def digest(code)
      OpenSSL::HMAC.hexdigest(
        "SHA256",
        Rails.application.secret_key_base,
        [*@binding, code].to_json,
      )
    end
  end
end
