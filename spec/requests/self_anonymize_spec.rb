# frozen_string_literal: true

RSpec.describe "Self-anonymization", type: :request do
  fab!(:user)
  let(:path) { "/self-anonymize.json" }
  let(:params) { { confirmation: user.username } }

  before do
    SiteSetting.self_anonymize_enabled = true
    SiteSetting.disable_emails = "no"
  end

  it "links the native admin toggle to new requests while keeping pending controls loaded" do
    sign_in(Fabricate(:admin))
    get "/admin/plugins.json"
    plugin =
      response.parsed_body.fetch("plugins").find { |row| row["name"] == "discourse-self-anonymize" }
    expect(plugin).to include("enabled" => true, "enabled_setting" => "self_anonymize_enabled")

    put "/admin/site_settings/self_anonymize_enabled.json",
        params: {
          self_anonymize_enabled: "false",
        }
    expect(response).to be_successful
    expect(SiteSetting.self_anonymize_enabled).to be(false)
    get "/admin/plugins/discourse-self-anonymize.json"
    expect(response.parsed_body).to include(
      "enabled" => false,
      "enabled_setting" => "self_anonymize_enabled",
    )
    expect(Discourse.plugins_by_name.fetch("discourse-self-anonymize")).to be_enabled
  end

  describe "admin pending count" do
    let(:count_path) { "/admin/self-anonymize/pending-count.json" }
    let(:admin) { Fabricate(:admin) }

    it "denies anonymous visitors, members and moderators" do
      get count_path
      expect(response.status).to eq(403)
      sign_in(user)
      get count_path
      expect(response.status).to eq(403)
      sign_out
      sign_in(Fabricate(:moderator))
      get count_path
      expect(response.status).to eq(403)
    end

    it "counts each pending member once, even with new requests disabled" do
      sign_in(user)
      2.times { post path, params: params }
      first_job = job_args
      sign_out
      other = Fabricate(:user)
      sign_in(other)
      post path, params: { confirmation: other.username }
      sign_out
      SiteSetting.self_anonymize_enabled = false
      sign_in(admin)
      get count_path
      expect(response.parsed_body).to eq("count" => 2)
      sign_out
      sign_in(other)
      delete path
      sign_out
      sign_in(admin)
      get count_path
      expect(response.parsed_body).to eq("count" => 1)
      freeze_time(25.hours.from_now)
      run_job(first_job)
      get count_path
      expect(response.parsed_body).to eq("count" => 0)
    end
  end

  def job_args
    Jobs::FinishSelfAnonymization.jobs.last.fetch("args").first.symbolize_keys
  end

  def send_notice
    args = Jobs::SelfAnonymizationNotice.jobs.last.fetch("args").first.symbolize_keys
    Jobs::SelfAnonymizationNotice.new.execute(args)
  end

  def run_job(args)
    Jobs::FinishSelfAnonymization.new.execute(args)
  end

  it "sends the final email to the original address and signs out immediately" do
    SiteSetting.self_anonymize_delay_enabled = false
    sign_in(user)
    original = user.email
    expect { post path, params: params.merge(mode: "immediate") }.to change {
      ActionMailer::Base.deliveries.size
    }.by(1)
    expect(response.parsed_body["anonymized"]).to be(true)
    expect(ActionMailer::Base.deliveries.last.to).to eq([original])
    expect(user.reload.email).to end_with("@anonymized.invalid")
    expect(DiscourseSelfAnonymize::STORE.get(user.id.to_s)).to be_nil
    get path
    expect(response.status).to eq(403)
  end

  it "does not allow a stale dialog or a client override to bypass the waiting period" do
    sign_in(user)
    post path, params: params.merge(mode: "immediate")
    expect(response.status).to eq(409)
    SiteSetting.self_anonymize_delay_enabled = false
    expect { post path, params: params }.not_to change { user.reload.email }
    expect(response.status).to eq(409)
  end

  it "keeps existing requests cancelable after switching to immediate mode" do
    sign_in(user)
    post path, params: params
    deadline = response.parsed_body.fetch("deadline")
    SiteSetting.self_anonymize_delay_enabled = false
    post path, params: params.merge(mode: "immediate")
    expect(response.parsed_body["deadline"]).to eq(deadline)
    delete path
    expect(response.parsed_body["deadline"]).to be_nil
  end

  it "proceeds even if the final email raises a delivery error" do
    SiteSetting.self_anonymize_delay_enabled = false
    sign_in(user)
    Email::Sender.any_instance.stubs(:send).raises(IOError)
    post path, params: params.merge(mode: "immediate")
    expect(user.reload.email).to end_with("@anonymized.invalid")
  end

  it "sends a notice, preserves the session and lets the member cancel" do
    sign_in(user)
    SiteSetting.self_anonymize_delay_hours = 3
    expect { post path, params: params }.to change { Jobs::SelfAnonymizationNotice.jobs.size }.by(1)
    expect { send_notice }.to change { ActionMailer::Base.deliveries.size }.by(1)
    expect(ActionMailer::Base.deliveries.last.to).to eq([user.email])
    deadline = response.parsed_body["deadline"]
    expect(deadline).to be_within(2).of(3.hours.from_now.to_i)
    args = job_args
    SiteSetting.self_anonymize_delay_hours = 1
    get path
    expect(response.parsed_body["deadline"]).to eq(deadline)
    expect { post path, params: params }.not_to change { Jobs::SelfAnonymizationNotice.jobs.size }
    delete path
    expect(response.parsed_body["deadline"]).to be_nil
    freeze_time(4.hours.from_now)
    expect { run_job(args) }.not_to change { user.reload.email }
  end

  it "does not let a canceled job execute a new request" do
    sign_in(user)
    post path, params: params
    original = job_args
    delete path
    post path, params: params
    replacement = job_args
    freeze_time(25.hours.from_now)
    expect { run_job(original) }.not_to change { user.reload.email }
    original_email = user.email
    expect { run_job(replacement) }.to change { ActionMailer::Base.deliveries.size }.by(1)
    expect(ActionMailer::Base.deliveries.last.to).to eq([original_email])
    expect(user.reload.email).not_to eq(original_email)
    expect { run_job(replacement) }.not_to change { user.reload.email }
  end

  it "still anonymizes when outgoing email is disabled" do
    sign_in(user)
    SiteSetting.disable_emails = "yes"
    post path, params: params
    expect(response.status).to eq(200)
    expect { send_notice }.not_to change { ActionMailer::Base.deliveries.size }
    args = job_args
    freeze_time(25.hours.from_now)
    expect { run_job(args) }.to change { user.reload.email }
  end

  it "keeps the request active and cancelable after a delivery exception" do
    sign_in(user)
    post path, params: params
    deadline = response.parsed_body.fetch("deadline")
    Email::Sender.any_instance.stubs(:send).raises(IOError)
    expect { send_notice }.to raise_error(IOError)
    get path
    expect(response.parsed_body["deadline"]).to eq(deadline)
    delete path
    expect(response.parsed_body["deadline"]).to be_nil
  end

  it "skips a queued notice after cancellation" do
    sign_in(user)
    post path, params: params
    delete path
    expect { send_notice }.not_to change { ActionMailer::Base.deliveries.size }
  end

  it "keeps confirmed requests when new requests are disabled" do
    sign_in(user)
    post path, params: params
    args = job_args
    SiteSetting.self_anonymize_enabled = false
    freeze_time(25.hours.from_now)
    expect { run_job(args) }.to change { user.reload.email }
  end

  it "keeps the plugin loaded and exposes the pending deadline when requests are off" do
    sign_in(user)
    post path, params: params
    deadline = response.parsed_body.fetch("deadline")
    SiteSetting.self_anonymize_enabled = false

    plugin = Discourse.plugins_by_name.fetch("discourse-self-anonymize")
    expect(Discourse.find_plugins({})).to include(plugin)
    data =
      CurrentUserSerializer
        .new(user, scope: Guardian.new(user), root: false)
        .as_json
        .with_indifferent_access
    expect(data[:can_self_anonymize]).to be(false)
    expect(data[:self_anonymization_pending][:deadline]).to eq(deadline)

    sign_out
    sign_in(Fabricate(:moderator))
    get "/u/#{user.username}.json"
    expect(response.parsed_body.fetch("user")["self_anonymization_deadline"]).to eq(deadline)
    get "/admin/users/#{user.id}.json"
    expect(response.parsed_body.fetch("self_anonymization_deadline")).to eq(deadline)
    sign_out
    sign_in(user)
    delete path
    expect(response.parsed_body["deadline"]).to be_nil
    post path, params: params
    expect(response.status).to eq(403)
  end

  it "allows the owner to cancel after the site switch is turned off" do
    sign_in(user)
    post path, params: params
    args = job_args
    SiteSetting.self_anonymize_enabled = false
    get path
    expect(response.parsed_body["deadline"]).to be_present
    delete path
    expect(response.status).to eq(200)
    freeze_time(25.hours.from_now)
    expect { run_job(args) }.not_to change { user.reload.email }
  end

  %i[suspended_till silenced_till].each do |field|
    it "honors an existing request despite a later #{field} penalty" do
      sign_in(user)
      post path, params: params
      args = job_args
      user.update!(field => 7.days.from_now)
      freeze_time(25.hours.from_now)
      run_job(args)
      expect(user.reload.email).to end_with("@anonymized.invalid")
    end
  end

  it "does not let a subsequent role change veto an accepted request" do
    sign_in(user)
    post path, params: params
    args = job_args
    user.update!(moderator: true)
    freeze_time(25.hours.from_now)
    expect { run_job(args) }.to change { user.reload.email }
  end

  %i[admin moderator].each do |role|
    it "shows the deadline to a #{role} without granting cancellation rights" do
      sign_in(user)
      post path, params: params
      deadline = response.parsed_body.fetch("deadline")
      sign_out
      sign_in(Fabricate(role))
      get "/u/#{user.username}.json"
      expect(response.parsed_body["user"]["self_anonymization_deadline"]).to eq(deadline)
      get "/admin/users/#{user.id}.json"
      expect(response.parsed_body.fetch("self_anonymization_deadline")).to eq(deadline)
      delete path, params: { user_id: user.id }
      get "/u/#{user.username}.json"
      expect(response.parsed_body["user"]["self_anonymization_deadline"]).to eq(deadline)
    end
  end

  it "omits the deadline for anonymous visitors and other members" do
    sign_in(user)
    post path, params: params
    sign_out
    get "/u/#{user.username}.json"
    expect(response.parsed_body.fetch("user")).not_to have_key("self_anonymization_deadline")
    sign_in(Fabricate(:user))
    get "/u/#{user.username}.json"
    expect(response.parsed_body.fetch("user")).not_to have_key("self_anonymization_deadline")
  end

  it "blocks cancellation during impersonation" do
    sign_in(user)
    post path, params: params
    User.any_instance.stubs(:is_impersonating).returns(true)
    delete path
    expect(response.status).to eq(403)
    expect(DiscourseSelfAnonymize::STORE.get(user.id.to_s)).to be_present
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
    args = job_args
    expect { run_job(args) }.not_to change { user.reload.email }
    expect(UserAuthToken.exists?(token.id)).to be(true)
    freeze_time(25.hours.from_now)
    run_job(args)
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
