# frozen_string_literal: true

RSpec.describe "Self-anonymization", type: :request do
  fab!(:user)
  let(:path) { "/self-anonymize.json" }
  let(:params) { { confirmation: user.username } }

  before { SiteSetting.self_anonymize_enabled = true }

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

  it "requires the exact username in the request body" do
    sign_in(user)
    [
      nil,
      "ANONYMISIEREN",
      user.username.swapcase,
      "#{user.username} ",
      [user.username],
    ].each do |word|
      post path, params: { confirmation: word }
      expect(response.status).to eq(422)
    end
    post "#{path}?confirmation=#{user.username}"
    expect(response.status).to eq(422)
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
