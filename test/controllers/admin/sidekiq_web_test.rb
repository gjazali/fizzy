require "test_helper"

class Admin::SidekiqWebTest < ActionDispatch::IntegrationTest
  test "staff can access sidekiq web" do
    sign_in_as :david
    Sidekiq::Web.expects(:call).returns([ 200, { "content-type" => "text/html" }, [ "Sidekiq" ] ])

    untenanted do
      get "/admin/jobs"
    end

    assert_response :success
    assert_equal "Sidekiq", response.body
  end

  test "non-staff cannot access sidekiq web" do
    sign_in_as :jz
    Sidekiq::Web.expects(:call).never

    untenanted do
      get "/admin/jobs"
    end

    assert_response :forbidden
  end

  test "unauthenticated users are redirected to sign in" do
    Sidekiq::Web.expects(:call).never

    untenanted do
      get "/admin/jobs"
    end

    assert_redirected_to new_session_path(script_name: nil)
  end

  test "tenanted requests redirect back to the account root" do
    sign_in_as :david
    Sidekiq::Web.expects(:call).never

    get "#{accounts("37s").slug}/admin/jobs"

    assert_redirected_to "#{accounts("37s").slug}/"
  end

  test "unknown account slug redirects to root" do
    sign_in_as :david
    Sidekiq::Web.expects(:call).never

    untenanted do
      get "/999999999/admin/jobs"
    end

    assert_redirected_to "/"
  end

  test "stale or non-SSO staff session redirects to single sign-on when SSO is configured" do
    sign_in_as :david
    Sidekiq::Web.expects(:call).never

    with_single_sign_on do
      untenanted do
        get "/admin/jobs"
      end

      assert_redirected_to new_session_single_sign_on_path(script_name: nil)
      assert_equal "http://www.example.com/admin/jobs/", session[:return_to_after_authenticating]
    end
  end

  test "non-HTML request with non-SSO staff session returns forbidden when SSO is configured" do
    sign_in_as :david
    Sidekiq::Web.expects(:call).never

    with_single_sign_on do
      untenanted do
        get "/admin/jobs", as: :json
      end

      assert_response :forbidden
    end
  end

  test "recent SSO staff session can access sidekiq web when SSO is configured" do
    sign_in_as :david
    Sidekiq::Web.expects(:call).returns([ 200, { "content-type" => "text/html" }, [ "Sidekiq" ] ])

    with_single_sign_on do
      current_session.update!(single_sign_on_authenticated_at: 1.hour.ago, single_sign_on_issuer: SINGLE_SIGN_ON_ISSUER)

      untenanted do
        get "/admin/jobs"
      end

      assert_response :success
      assert_equal "Sidekiq", response.body
    end
  end
end
