require "test_helper"

class Account::ImportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @identity = identities(:david)
    sign_in_as @identity
  end

  test "new for a member of the admin group with single sign-on" do
    current_session.update!(single_sign_on_authenticated_at: Time.current, single_sign_on_issuer: SINGLE_SIGN_ON_ISSUER, single_sign_on_groups: [ "/fizzy/admin" ])

    with_single_sign_on admin_group: "/fizzy/admin" do
      untenanted do
        get new_account_import_path
      end
    end

    assert_response :success
  end

  test "show outside the account group with single sign-on" do
    account = accounts("37s")
    import = Account::Import.create!(account: account, identity: @identity)
    current_session.update!(single_sign_on_authenticated_at: Time.current, single_sign_on_issuer: SINGLE_SIGN_ON_ISSUER, single_sign_on_groups: [ "/sales" ])

    with_single_sign_on do
      account.update!(single_sign_on_group: "/engineering")

      get account_import_path(import, script_name: account.slug)
    end

    assert_response :forbidden
    assert_select "h1", text: "Account access denied"
  end

  test "create outside the admin group with single sign-on" do
    current_session.update!(single_sign_on_authenticated_at: Time.current, single_sign_on_issuer: SINGLE_SIGN_ON_ISSUER, single_sign_on_groups: [ "/sales" ])

    with_single_sign_on admin_group: "/fizzy/admin" do
      untenanted do
        assert_no_difference -> { Account.count } do
          post account_imports_path, params: { file: fixture_file_upload("moon.jpg", "image/jpeg") }
        end

        assert_redirected_to session_menu_url
      end
    end
  end

  test "create with an uploaded file creates an account, attaches the file, and enqueues the import job" do
    tempfile = Tempfile.new([ "export", ".zip" ])
    tempfile.write("zip bytes")
    tempfile.rewind
    upload = Rack::Test::UploadedFile.new(tempfile.path, "application/zip", original_filename: "export.zip")

    untenanted do
      assert_difference -> { Account.count }, +1 do
        assert_difference -> { Account::Import.count }, +1 do
          assert_enqueued_with(job: Account::DataImportJob) do
            post account_imports_path, params: { file: upload }
          end
        end
      end
    end

    import = Account::Import.order(:id).last
    assert import.file.attached?
    assert_redirected_to account_import_path(import, script_name: import.account.slug)
  ensure
    tempfile&.close
    tempfile&.unlink
  end

  test "create without a file does not create an account or enqueue an import job" do
    untenanted do
      assert_no_difference -> { Account.count } do
        assert_no_difference -> { Account::Import.count } do
          assert_no_enqueued_jobs only: Account::DataImportJob do
            post account_imports_path
          end
        end
      end

      assert_redirected_to new_account_import_path
      assert_equal "Please choose a file to import.", flash[:alert]
    end
  end

  test "create with a blank or non-file param does not create an account or enqueue an import job" do
    [ "", "not-a-signed-id", [ "a" ], { nested: "value" } ].each do |invalid_file|
      untenanted do
        assert_no_difference -> { Account.count } do
          assert_no_difference -> { Account::Import.count } do
            assert_no_enqueued_jobs only: Account::DataImportJob do
              post account_imports_path, params: { file: invalid_file }
            end
          end
        end

        assert_redirected_to new_account_import_path
        assert_equal "Please choose a file to import.", flash[:alert]
      end
    end
  end
end
