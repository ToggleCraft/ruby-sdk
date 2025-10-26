# Framework Integration

Production-ready integrations for popular Ruby frameworks and tools.

## Table of Contents

- [Rails](#rails)
- [Sidekiq](#sidekiq)
- [Sinatra](#sinatra)
- [Hanami](#hanami)
- [Roda](#roda)
- [Testing](#testing)

---

## Rails

Production-ready Rails integration with helpers, view support, and testing patterns.

### Setup

#### 1. Add to Gemfile

```ruby
gem 'togglecraft'
```

#### 2. Create initializer

```ruby
# config/initializers/togglecraft.rb
Rails.application.config.togglecraft = ToggleCraft::Client.new(
  sdk_key: Rails.application.credentials.dig(:togglecraft, :sdk_key),
  cache_adapter: :memory,
  logger: Rails.logger,
  debug: Rails.env.development?
)

# Connect on initialization
Rails.application.config.togglecraft.connect

# Clean up on shutdown
at_exit do
  Rails.application.config.togglecraft.destroy if defined?(Rails.application.config.togglecraft)
end

# Log initialization
Rails.logger.info "ToggleCraft initialized with #{Rails.application.config.togglecraft.all_flag_keys.length} flags"
```

#### 3. Store SDK key in credentials

```bash
# Edit credentials
EDITOR=vim rails credentials:edit

# Add:
togglecraft:
  sdk_key: tc_live_your_key_here
```

### Controller Integration

#### Helper methods

```ruby
# app/controllers/application_controller.rb
class ApplicationController < ActionController::Base
  helper_method :togglecraft, :feature_enabled?, :feature_variant

  private

  # Access the client
  def togglecraft
    Rails.application.config.togglecraft
  end

  # Check if feature is enabled
  def feature_enabled?(flag_key, additional_context = {})
    context = default_context.merge(additional_context)
    togglecraft.enabled?(flag_key, context)
  end

  # Get feature variant
  def feature_variant(flag_key, additional_context = {})
    context = default_context.merge(additional_context)
    togglecraft.variant(flag_key, context)
  end

  # Default evaluation context
  def default_context
    return {} unless current_user

    {
      user: {
        id: current_user.id,
        email: current_user.email,
        plan: current_user.plan,
        created_at: current_user.created_at.iso8601
      },
      request: {
        ip: request.remote_ip,
        country: request.headers['CF-IPCountry']  # If using Cloudflare
      }
    }
  end
end
```

#### Usage in controllers

```ruby
class DashboardController < ApplicationController
  def index
    if feature_enabled?('premium-dashboard')
      @widgets = premium_widgets
      render :premium
    else
      @widgets = standard_widgets
      render :standard
    end
  end

  def show
    variant = feature_variant('dashboard-layout')

    case variant
    when 'compact'
      render :show_compact
    when 'detailed'
      render :show_detailed
    else
      render :show
    end
  end
end
```

### View Helpers

Use in ERB templates:

```erb
<!-- app/views/dashboard/index.html.erb -->
<% if feature_enabled?('premium-features') %>
  <%= render 'premium_features' %>
<% end %>

<% case feature_variant('pricing-test') %>
<% when 'variant-a' %>
  <%= render 'pricing_variant_a' %>
<% when 'variant-b' %>
  <%= render 'pricing_variant_b' %>
<% else %>
  <%= render 'pricing_control' %>
<% end %>

<!-- Conditional rendering -->
<div class="dashboard">
  <% if feature_enabled?('new-analytics') %>
    <%= render 'analytics/new_dashboard' %>
  <% else %>
    <%= render 'analytics/legacy_dashboard' %>
  <% end %>
</div>
```

### Model Integration

```ruby
# app/models/user.rb
class User < ApplicationRecord
  def feature_enabled?(flag_key)
    togglecraft.enabled?(flag_key, context_for_flags)
  end

  def feature_variant(flag_key)
    togglecraft.variant(flag_key, context_for_flags)
  end

  private

  def togglecraft
    Rails.application.config.togglecraft
  end

  def context_for_flags
    {
      user: {
        id: id,
        email: email,
        plan: plan,
        created_at: created_at.iso8601,
        admin: admin?
      }
    }
  end
end

# Usage
user = User.find(params[:id])
if user.feature_enabled?('beta-features')
  # Show beta features
end
```

### Background Jobs

```ruby
# app/jobs/process_user_job.rb
class ProcessUserJob < ApplicationJob
  queue_as :default

  def perform(user_id)
    user = User.find(user_id)

    if togglecraft.enabled?('new-processing', user: { id: user.id })
      new_processing_logic(user)
    else
      legacy_processing_logic(user)
    end
  end

  private

  def togglecraft
    Rails.application.config.togglecraft
  end
end
```

### Mailer Integration

```ruby
# app/mailers/user_mailer.rb
class UserMailer < ApplicationMailer
  def welcome_email(user)
    @user = user
    @use_new_design = togglecraft.enabled?('new-email-design',
      user: { id: user.id, plan: user.plan }
    )

    mail(to: @user.email, subject: 'Welcome!')
  end

  private

  def togglecraft
    Rails.application.config.togglecraft
  end
end
```

```erb
<!-- app/views/user_mailer/welcome_email.html.erb -->
<% if @use_new_design %>
  <%= render 'new_design_email' %>
<% else %>
  <%= render 'legacy_email' %>
<% end %>
```

### Advanced: Concern for Features

```ruby
# app/controllers/concerns/feature_flagging.rb
module FeatureFlagging
  extend ActiveSupport::Concern

  included do
    helper_method :feature_enabled?, :feature_variant, :in_rollout?
  end

  private

  def togglecraft
    Rails.application.config.togglecraft
  end

  def feature_enabled?(flag_key, additional_context = {})
    togglecraft.enabled?(flag_key, build_context(additional_context))
  end

  def feature_variant(flag_key, additional_context = {})
    togglecraft.variant(flag_key, build_context(additional_context))
  end

  def in_rollout?(flag_key, additional_context = {})
    togglecraft.in_percentage?(flag_key, build_context(additional_context))
  end

  def build_context(additional_context = {})
    base_context.deep_merge(additional_context)
  end

  def base_context
    {
      user: current_user_context,
      request: request_context,
      session: session_context
    }
  end

  def current_user_context
    return {} unless current_user

    {
      id: current_user.id,
      email: current_user.email,
      plan: current_user.plan,
      admin: current_user.admin?,
      created_at: current_user.created_at.iso8601
    }
  end

  def request_context
    {
      ip: request.remote_ip,
      path: request.path,
      method: request.method
    }
  end

  def session_context
    {
      id: session.id,
      authenticated: user_signed_in?
    }
  end
end

# Include in ApplicationController
class ApplicationController < ActionController::Base
  include FeatureFlagging
end
```

---

## Sidekiq

Production-ready integration for Sidekiq background jobs.

### Setup

```ruby
# config/initializers/togglecraft.rb
# Use the same global client as Rails
# Connection pooling ensures thread safety

# For Sidekiq-specific client (advanced):
Sidekiq.configure_server do |config|
  config.on(:startup) do
    $togglecraft_sidekiq = ToggleCraft::Client.new(
      sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
      share_connection: true,  # Share across workers
      logger: Sidekiq.logger
    )
    $togglecraft_sidekiq.connect
  end

  config.on(:shutdown) do
    $togglecraft_sidekiq&.destroy
  end
end
```

### Worker Integration

#### Basic usage

```ruby
class UserProcessingWorker
  include Sidekiq::Worker

  def perform(user_id)
    user = User.find(user_id)

    if togglecraft.enabled?('batch-processing', user: { id: user.id })
      batch_process(user)
    else
      single_process(user)
    end
  end

  private

  def togglecraft
    # Use global client
    Rails.application.config.togglecraft
  end
end
```

#### Advanced: Worker with retry logic

```ruby
class DataSyncWorker
  include Sidekiq::Worker
  sidekiq_options retry: 5

  def perform(organization_id)
    org = Organization.find(organization_id)

    # Check feature before expensive operation
    unless togglecraft.enabled?('data-sync', organization: { id: org.id })
      logger.info "Data sync disabled for org #{org.id}"
      return
    end

    # Use variant to choose sync strategy
    strategy = togglecraft.variant('sync-strategy', organization: { id: org.id })

    case strategy
    when 'incremental'
      incremental_sync(org)
    when 'full'
      full_sync(org)
    else
      legacy_sync(org)
    end
  end

  private

  def togglecraft
    Rails.application.config.togglecraft
  end
end
```

#### Percentage rollouts in workers

```ruby
class NotificationWorker
  include Sidekiq::Worker

  def perform(user_id, notification_type)
    user = User.find(user_id)

    # Gradually roll out new notification system
    if togglecraft.in_percentage?('new-notifications', user: { id: user.id })
      send_new_notification(user, notification_type)
    else
      send_legacy_notification(user, notification_type)
    end
  end

  private

  def togglecraft
    Rails.application.config.togglecraft
  end
end
```

### Monitoring

```ruby
# Add to initializer or concern
module SidekiqFeatureMonitoring
  def feature_enabled?(flag_key, context = {})
    start_time = Time.now
    result = togglecraft.enabled?(flag_key, context)
    duration = (Time.now - start_time) * 1000

    StatsD.histogram('sidekiq.feature_flag.evaluation_time', duration)
    StatsD.increment("sidekiq.feature_flag.#{flag_key}.#{result ? 'enabled' : 'disabled'}")

    result
  end
end

class ApplicationWorker
  include Sidekiq::Worker
  include SidekiqFeatureMonitoring
end
```

---

## Sinatra

Lightweight integration for Sinatra applications.

### Setup

```ruby
# app.rb
require 'sinatra'
require 'togglecraft'

# Initialize client
configure do
  set :togglecraft, ToggleCraft::Client.new(
    sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
    logger: Logger.new(STDOUT)
  )

  settings.togglecraft.connect
end

# Helper methods
helpers do
  def togglecraft
    settings.togglecraft
  end

  def feature_enabled?(flag_key, context = {})
    togglecraft.enabled?(flag_key, context)
  end

  def current_user_context
    return {} unless session[:user_id]

    {
      user: {
        id: session[:user_id],
        email: session[:user_email]
      }
    }
  end
end

# Clean up on exit
at_exit do
  settings.togglecraft.destroy
end
```

### Usage in routes

```ruby
get '/dashboard' do
  context = current_user_context

  if feature_enabled?('premium-dashboard', context)
    erb :premium_dashboard
  else
    erb :standard_dashboard
  end
end

get '/pricing' do
  variant = togglecraft.variant('pricing-test', current_user_context)

  case variant
  when 'variant-a'
    @pricing_model = :monthly
  when 'variant-b'
    @pricing_model = :annual
  else
    @pricing_model = :default
  end

  erb :pricing
end
```

### Modular Sinatra app

```ruby
# app.rb
require 'sinatra/base'
require 'togglecraft'

class MyApp < Sinatra::Base
  configure do
    set :togglecraft, ToggleCraft::Client.new(
      sdk_key: ENV['TOGGLECRAFT_SDK_KEY']
    )
    settings.togglecraft.connect
  end

  helpers do
    def togglecraft
      settings.togglecraft
    end
  end

  get '/' do
    if togglecraft.enabled?('new-homepage')
      erb :new_home
    else
      erb :home
    end
  end

  at_exit do
    settings.togglecraft&.destroy
  end
end
```

---

## Hanami

Integration for Hanami (formerly Lotus) applications.

### Setup

```ruby
# config/boot.rb
require 'togglecraft'

Hanami.application.configure do
  before_load do
    @togglecraft = ToggleCraft::Client.new(
      sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
      logger: Hanami.logger
    )
    @togglecraft.connect
  end
end

# Make available to app
module Togglecraft
  def self.client
    Hanami.application.instance_variable_get(:@togglecraft)
  end
end
```

### Usage in actions

```ruby
# apps/web/controllers/dashboard/index.rb
module Web
  module Controllers
    module Dashboard
      class Index
        include Web::Action

        def call(params)
          context = {
            user: {
              id: current_user.id,
              email: current_user.email
            }
          }

          if togglecraft.enabled?('premium-features', context)
            # Render premium dashboard
          else
            # Render standard dashboard
          end
        end

        private

        def togglecraft
          Togglecraft.client
        end
      end
    end
  end
end
```

---

## Roda

Integration for Roda applications.

### Setup

```ruby
# app.rb
require 'roda'
require 'togglecraft'

class App < Roda
  # Initialize ToggleCraft
  configure do |c|
    c[:togglecraft] = ToggleCraft::Client.new(
      sdk_key: ENV['TOGGLECRAFT_SDK_KEY']
    )
    c[:togglecraft].connect
  end

  plugin :render
  plugin :all_verbs

  # Helper method
  def togglecraft
    opts[:togglecraft]
  end

  def current_user_context
    return {} unless session['user_id']

    {
      user: {
        id: session['user_id'],
        email: session['user_email']
      }
    }
  end

  route do |r|
    r.root do
      if togglecraft.enabled?('new-homepage', current_user_context)
        view 'new_home'
      else
        view 'home'
      end
    end

    r.on 'dashboard' do
      variant = togglecraft.variant('dashboard-layout', current_user_context)

      case variant
      when 'compact'
        view 'dashboard_compact'
      when 'expanded'
        view 'dashboard_expanded'
      else
        view 'dashboard'
      end
    end
  end

  # Cleanup
  at_exit do
    opts[:togglecraft]&.destroy
  end
end
```

---

## Testing

Production-ready testing patterns for RSpec and Minitest.

### RSpec

#### Setup

```ruby
# spec/spec_helper.rb or spec/rails_helper.rb
RSpec.configure do |config|
  # Mock togglecraft by default
  config.before(:each) do
    allow_any_instance_of(ToggleCraft::Client)
      .to receive(:enabled?)
      .and_return(false)

    allow_any_instance_of(ToggleCraft::Client)
      .to receive(:variant)
      .and_return(nil)

    allow_any_instance_of(ToggleCraft::Client)
      .to receive(:in_percentage?)
      .and_return(false)
  end

  # Clean up connection pool after suite
  config.after(:suite) do
    ToggleCraft::ConnectionPool.clear(force: true)
  end
end
```

#### Testing with flags enabled

```ruby
# spec/controllers/dashboard_controller_spec.rb
RSpec.describe DashboardController, type: :controller do
  let(:togglecraft) { Rails.application.config.togglecraft }

  describe 'GET #index' do
    context 'when premium-dashboard flag is enabled' do
      before do
        allow(togglecraft).to receive(:enabled?)
          .with('premium-dashboard', anything)
          .and_return(true)
      end

      it 'renders premium dashboard' do
        get :index
        expect(response).to render_template(:premium)
      end
    end

    context 'when premium-dashboard flag is disabled' do
      before do
        allow(togglecraft).to receive(:enabled?)
          .with('premium-dashboard', anything)
          .and_return(false)
      end

      it 'renders standard dashboard' do
        get :index
        expect(response).to render_template(:standard)
      end
    end
  end
end
```

#### Testing with variants

```ruby
RSpec.describe PricingController, type: :controller do
  let(:togglecraft) { Rails.application.config.togglecraft }

  describe 'GET #index' do
    context 'with variant-a' do
      before do
        allow(togglecraft).to receive(:variant)
          .with('pricing-test', anything)
          .and_return('variant-a')
      end

      it 'shows variant A pricing' do
        get :index
        expect(assigns(:pricing_model)).to eq('monthly')
      end
    end

    context 'with variant-b' do
      before do
        allow(togglecraft).to receive(:variant)
          .with('pricing-test', anything)
          .and_return('variant-b')
      end

      it 'shows variant B pricing' do
        get :index
        expect(assigns(:pricing_model)).to eq('annual')
      end
    end
  end
end
```

#### Testing percentage rollouts

```ruby
RSpec.describe NotificationService do
  let(:togglecraft) { Rails.application.config.togglecraft }

  describe '#send_notification' do
    context 'when user is in rollout' do
      before do
        allow(togglecraft).to receive(:in_percentage?)
          .with('new-notifications', user: { id: user.id })
          .and_return(true)
      end

      it 'uses new notification system' do
        expect(service).to receive(:send_new_notification)
        service.send_notification(user)
      end
    end

    context 'when user is not in rollout' do
      before do
        allow(togglecraft).to receive(:in_percentage?)
          .with('new-notifications', user: { id: user.id })
          .and_return(false)
      end

      it 'uses legacy notification system' do
        expect(service).to receive(:send_legacy_notification)
        service.send_notification(user)
      end
    end
  end
end
```

#### Helper for testing

```ruby
# spec/support/feature_flag_helpers.rb
module FeatureFlagHelpers
  def enable_feature(flag_key)
    allow(togglecraft).to receive(:enabled?)
      .with(flag_key, anything)
      .and_return(true)
  end

  def disable_feature(flag_key)
    allow(togglecraft).to receive(:enabled?)
      .with(flag_key, anything)
      .and_return(false)
  end

  def set_variant(flag_key, variant)
    allow(togglecraft).to receive(:variant)
      .with(flag_key, anything)
      .and_return(variant)
  end

  def include_in_rollout(flag_key)
    allow(togglecraft).to receive(:in_percentage?)
      .with(flag_key, anything)
      .and_return(true)
  end

  def togglecraft
    Rails.application.config.togglecraft
  end
end

RSpec.configure do |config|
  config.include FeatureFlagHelpers
end

# Usage in tests
RSpec.describe MyController do
  it 'shows premium features when enabled' do
    enable_feature('premium-features')
    get :index
    expect(response.body).to include('Premium Content')
  end
end
```

### Minitest

```ruby
# test/test_helper.rb
class ActiveSupport::TestCase
  def setup
    # Mock togglecraft client
    @togglecraft_mock = Minitest::Mock.new
    Rails.application.config.togglecraft = @togglecraft_mock
  end

  def enable_feature(flag_key)
    @togglecraft_mock.expect(:enabled?, true, [flag_key, Hash])
  end

  def disable_feature(flag_key)
    @togglecraft_mock.expect(:enabled?, false, [flag_key, Hash])
  end

  def set_variant(flag_key, variant)
    @togglecraft_mock.expect(:variant, variant, [flag_key, Hash])
  end

  def teardown
    @togglecraft_mock.verify
  end
end

# Usage
class DashboardControllerTest < ActionDispatch::IntegrationTest
  test 'shows premium dashboard when flag enabled' do
    enable_feature('premium-dashboard')
    get dashboard_url
    assert_response :success
    assert_select 'h1', 'Premium Dashboard'
  end

  test 'shows standard dashboard when flag disabled' do
    disable_feature('premium-dashboard')
    get dashboard_url
    assert_response :success
    assert_select 'h1', 'Dashboard'
  end
end
```

---

## Best Practices

### 1. Single Client Instance

Create one client instance and reuse it throughout the application:

```ruby
# ✅ GOOD - Single instance
Rails.application.config.togglecraft = ToggleCraft::Client.new(...)

# ❌ BAD - Multiple instances
def togglecraft
  ToggleCraft::Client.new(...)  # Creates new client every time!
end
```

### 2. Default to Safe Behavior

Always provide defaults that keep the application functional:

```ruby
# ✅ GOOD - Fails safely
if feature_enabled?('new-feature', {}, default: false)
  use_new_feature
else
  use_existing_feature  # App still works
end
```

### 3. Test Both Code Paths

Always test both enabled and disabled states:

```ruby
context 'with feature enabled' do
  before { enable_feature('my-feature') }
  # Test enabled behavior
end

context 'with feature disabled' do
  before { disable_feature('my-feature') }
  # Test disabled behavior
end
```

### 4. Monitor Feature Usage

Track which features are being used:

```ruby
def feature_enabled?(flag_key, context = {})
  result = togglecraft.enabled?(flag_key, context)

  StatsD.increment("features.#{flag_key}.#{result ? 'enabled' : 'disabled'}")

  result
end
```
