# frozen_string_literal: true

RSpec.describe "Self-anonymization", type: :request do
  let(:password) { "Local-test-secret-9246" }
  let(:user) { Fabricate(:user, password: password) }
  let(:path) { "/self-anonymize.json" }
  let(:params) { { password: password } }

  before do
    SiteSetting.self_anonymize_enabled = true
    SiteSetting.self_anonymize_method = "password"
  end

  it "does not fall back when local login is unavailable" do
    sign_in(user)
    SiteSetting.enable_local_logins = false
    post path, params: { username: user.username }
    expect(response.status).to eq(403)
  end

  it "accepts the exact username only in username mode" do
    SiteSetting.self_anonymize_method = "username"
    sign_in(user)
    post path, params: params
    expect(response.status).to eq(422)
    post path, params: { username: user.username }
    expect(response.status).to eq(200)
  end

  it "refuses to send codes to unconfirmed addresses" do
    SiteSetting.self_anonymize_method = "email"
    SiteSetting.disable_emails = "no"
    sign_in(user)
    expect(user.email_confirmed?).to be_falsey
    post "/self-anonymize/code.json"
    expect(response.status).to eq(403)
  end

  context "with email confirmation" do
    let(:send_path) { "/self-anonymize/code.json" }

    before do
      SiteSetting.self_anonymize_method = "email"
      SiteSetting.disable_emails = "no"
      user.activate
      expect(user.email_confirmed?).to be_truthy
      sign_in(user)
    end

    def request_code
      post send_path
      expect(response.status).to eq(200)
      mail = ActionMailer::Base.deliveries.last
      expect(mail.to).to eq([user.email])
      code = (mail.text_part || mail).body.decoded[/\b[0-9]{6}\b/]
      expect(code).to be_present
      expect(response.body).not_to include(code)
      code
    end

    it "supports passwordless accounts and only accepts the emailed code" do
      user.user_password.destroy!
      code = request_code
      post path, params: { username: user.username }
      expect(response.status).to eq(422)
      post path, params: { verification_code: code }
      expect(response.status).to eq(200)
      expect(user.reload.email).to end_with("@anonymized.invalid")
      expect(Discourse.redis.get("self-anonymize:#{user.id}")).to be_nil
    end

    it "invalidates a code after the configured attempt limit" do
      SiteSetting.self_anonymize_code_attempts = 1
      code = request_code
      post path, params: { verification_code: "invalid" }
      expect(response.status).to eq(422)
      post path, params: { verification_code: code }
      expect(response.status).to eq(422)
    end

    it "rejects a code after expiry" do
      code = request_code
      freeze_time(11.minutes.from_now)
      post path, params: { verification_code: code }
      expect(response.status).to eq(422)
    end

    it "rejects the code in another session" do
      code = request_code
      sign_out
      sign_in(user)
      post path, params: { verification_code: code }
      expect(response.status).to eq(422)
    end
  end

  it "requires a session" do
    post path, params: params
    expect(response.status).to eq(403)
  end

  it "ignores target IDs, preserves authorship, replaces IPs and revokes sessions" do
    other = Fabricate(:user)
    original = other.username
    topic_post = Fabricate(:post, user: user)
    token = UserAuthToken.generate!(user_id: user.id)
    sign_in(user)
    post path, params: params.merge(user_id: other.id)
    expect(response.status).to eq(200)
    expect(user.reload.email).to end_with("@anonymized.invalid")
    expect(user.ip_address.to_s).to eq("0.0.0.0")
    expect(user.registration_ip_address.to_s).to eq("0.0.0.0")
    expect(topic_post.reload.user_id).to eq(user.id)
    expect(topic_post.topic.reload).to be_present
    expect(other.reload.username).to eq(original)
    expect(UserAuthToken.exists?(token.id)).to be(false)
    expect(Jobs::AnonymizeUser.jobs.map { |job| job["args"].first }).to include(
      a_hash_including("user_id" => user.id, "anonymize_ip" => "0.0.0.0"),
    )
  end

  it "rejects incorrect passwords and the previous username confirmation" do
    sign_in(user)
    original = user.email
    post path, params: { confirmation: user.username }
    expect(response.status).to eq(422)
    post path, params: { password: user.username }
    expect(response.status).to eq(422)
    post path, params: { password: "#{password} " }
    expect(response.status).to eq(422)
    expect(user.reload.email).to eq(original)
    expect(user.confirm_password?(password)).to be(true)
  end

  it "only accepts a bounded password string in the body" do
    sign_in(user)
    ["", [password], "a" * (UserPassword::MAX_PASSWORD_LENGTH + 1)].each do |value|
      post path, params: { password: value }
      expect(response.status).to eq(422)
    end
    post "#{path}?password=#{password}"
    expect(response.status).to eq(422)
  end

  it "rejects accounts without a local password" do
    sign_in(user)
    user.user_password.destroy!
    post path, params: params
    expect(response.status).to eq(403)
  end

  it "limits repeated attempts even when the next password is correct" do
    sign_in(user)
    disabled = RateLimiter.disabled?
    RateLimiter.enable
    5.times do
      post path, params: { password: "incorrect" }
      expect(response.status).to eq(422)
    end
    expect { post path, params: params }.not_to change { user.reload.email }
    expect(response.status).to eq(429)
  ensure
    RateLimiter.disable if disabled
  end

  it "rejects expired credentials" do
    sign_in(user)
    user.user_password.update_column(:password_expired_at, 1.hour.ago)
    post path, params: params
    expect(response.status).to eq(403)
  end

  it "honors the site switch" do
    sign_in(user)
    SiteSetting.self_anonymize_enabled = false
    expect { post path, params: params }.not_to change { user.reload.email }
    expect(response).not_to be_successful
  end

  %i[admin moderator].each do |role|
    it "denies #{role} accounts" do
      sign_in(Fabricate(role))
      post path, params: params
      expect(response.status).to eq(403)
    end
  end

  %i[suspended_till silenced_till].each do |field|
    it "denies users with #{field} set in the future" do
      sign_in(user)
      user.update!(field => 1.day.from_now)
      expect { post path, params: params }.not_to change { user.reload.email }
      expect(response).not_to be_successful
    end
  end

  it "rejects a missing CSRF token" do
    sign_in(user)
    controller = DiscourseSelfAnonymize::AccountsController
    previous = controller.allow_forgery_protection
    begin
      controller.allow_forgery_protection = true
      expect { post path, params: params }.not_to change { user.reload.email }
      expect(response.status).to eq(403)
    ensure
      controller.allow_forgery_protection = previous
    end
  end
end
