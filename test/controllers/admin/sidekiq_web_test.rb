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
end
