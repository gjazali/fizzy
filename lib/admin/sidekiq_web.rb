require "sidekiq/web"
require "sidekiq/cron/web"

class Admin::SidekiqWeb
  def self.call(env)
    new(env).call
  end

  def initialize(env)
    @env = env
    @request = ActionDispatch::Request.new(env)
  end

  def call
    if Current.account.present?
      redirect_to "#{Current.account.slug}/"
    elsif @env["fizzy.external_account_id"].present?
      redirect_to "/"
    elsif (session = find_session_by_cookie).nil?
      redirect_to Rails.application.routes.url_helpers.new_session_path(script_name: nil)
    elsif single_sign_on_reauthentication_required?(session)
      request_single_sign_on
    elsif !session.identity&.staff?
      [ 403, { "content-type" => "text/plain" }, [] ]
    else
      Sidekiq::Web.call(@env)
    end
  end

  private
    def find_session_by_cookie
      Session.find_signed(@request.cookie_jar.signed[:session_token])
    end

    def single_sign_on_reauthentication_required?(session)
      SingleSignOn.configured? && !session.recently_authenticated_by_single_sign_on?
    end

    def request_single_sign_on
      if @request.format.html?
        if @request.get?
          @request.session[:return_to_after_authenticating] = @request.url
        end

        redirect_to Rails.application.routes.url_helpers.new_session_single_sign_on_path(script_name: nil)
      else
        [ 403, { "content-type" => "text/plain" }, [] ]
      end
    end

    def redirect_to(location)
      [ 302, { "location" => location, "content-type" => "text/plain" }, [] ]
    end
end
