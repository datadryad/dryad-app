RSpec.feature 'AdminPaths', type: :feature do
  include Mocks::Salesforce

  before(:each) do
    create(:tenant)
  end

  context :admin_dashboard_path do
    it 'is not accessible by regular users' do
      sign_in
      visit admin_dashboard_path
      # User should be redirected to the My datasets page
      expect(page).to have_text('My datasets')
    end

    it 'is accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit admin_dashboard_path
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit admin_dashboard_path
      expect(page).to have_text('Admin dashboard')
    end
  end

  context :partner_dashboard_path do
    before(:each) { @tenant = create(:tenant_ucop) }

    it 'is not accessible by regular users' do
      sign_in
      visit partner_dashboard_path(type: 'institution', id: 'ucop')
      # User should be redirected to the My datasets page
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by unrelated admins' do
      org = create(:journal_organization)
      sign_in(create(:user, role: 'admin', role_object: org))
      visit partner_dashboard_path(type: 'institution', id: 'ucop')
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by tenant admins' do
      sign_in(create(:user, role: 'admin', role_object: @tenant, tenant_id: 'ucop'))
      visit partner_dashboard_path(type: 'institution', id: 'ucop')
      expect(page).to have_text('Partner dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit partner_dashboard_path(type: 'institution', id: 'ucop')
      expect(page).to have_text('Partner dashboard')
    end

  end

  context :curation_activity_path do
    before(:each) do
      mock_salesforce!
      @user = create(:user)
      @dataset = create(:resource, user: @user)
      @path = url_for(controller: '/stash_engine/admin_datasets', action: 'index',
                      id: @dataset.identifier_id, only_path: true)
    end

    it 'is not accessible by regular users' do
      sign_in(@user)
      visit @path
      # User should be redirected to the My datasets page
      expect(page).to have_text('My datasets')
    end

    it 'is accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit @path
      expect(page).to have_text('This is the dataset activity page.')
      expect(page).to have_text(@dataset.title.to_s)
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit @path
      expect(page).to have_text('This is the dataset activity page.')
      expect(page).to have_text(@dataset.title.to_s)
    end
  end

  context :curation_stats_path do
    it 'is not accessible by regular users' do
      sign_in
      visit curation_stats_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit curation_stats_path
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit curation_stats_path
      expect(page).to have_text('Recent statistics are available in the table below')
    end
  end

  context :journals_public_path do
    it 'is not fully accessibile by regular users' do
      sign_in
      visit journals_public_path
      expect(page).to have_text('Journals')
      expect(page).not_to have_text('Payment plan')
    end

    it 'is not fully accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit journals_public_path
      expect(page).to have_text('Journals')
      expect(page).not_to have_text('Payment plan')
    end

    it 'is not fully accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit journals_public_path
      expect(page).to have_text('Journals')
      expect(page).not_to have_text('Payment plan')
    end

    it 'is fully accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit journals_public_path
      expect(page).to have_text('Journals')
      expect(page).to have_text('Payment plan')
    end
  end

  context :pub_updater_path do
    it 'is not accessible by regular users' do
      sign_in
      visit publication_updater_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit publication_updater_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by dryad admins' do
      sign_in(create(:user,  role: 'admin'))
      visit publication_updater_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by curators' do
      sign_in(create(:user, role: 'curator'))
      visit publication_updater_path
      expect(page).to have_text('Publication updater')
    end

    it 'is accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit publication_updater_path
      expect(page).to have_text('Publication updater')
    end

    it 'is accessible by data managers' do
      sign_in(create(:user, role: 'manager'))
      visit publication_updater_path
      expect(page).to have_text('Publication updater')
    end

    it 'is accessible by super users' do
      sign_in(create(:user, role: 'superuser'))
      visit publication_updater_path
      expect(page).to have_text('Publication updater')
    end
  end

  context :deleted_data_path do
    it 'is not accessible by regular users' do
      sign_in
      visit deleted_data_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit deleted_data_path
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit deleted_data_path
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by dryad admins' do
      sign_in(create(:user,  role: 'admin'))
      visit deleted_data_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by curators' do
      sign_in(create(:user, role: 'curator'))
      visit deleted_data_path
      expect(page).to have_text('Deleted datasets')
    end
  end

  context :users_path do
    it 'is not accessible by regular users' do
      sign_in
      visit users_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit users_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit users_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit users_path
      expect(page).to have_text('Manage users')
    end
  end

  context :tenants_path do
    it 'is not accessible by regular users' do
      sign_in
      visit tenants_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit tenants_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit tenants_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit tenants_path
      expect(page).to have_text('Manage partner institutions')
    end
  end

  context :journals_path do
    it 'is not accessible by regular users' do
      sign_in
      visit journals_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit journals_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit journals_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit journals_path
      expect(page).to have_text('Manage journals')
    end
  end

  context :journal_organizations_path do
    it 'is not accessible by regular users' do
      sign_in
      visit journal_organizations_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit journal_organizations_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit journal_organizations_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit journal_organizations_path
      expect(page).to have_text('Manage publishers')
    end
  end

  context :cedar_template_index_path do
    it 'is not accessible by regular users' do
      sign_in
      visit cedar_template_index_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit cedar_template_index_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit cedar_template_index_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit cedar_template_index_path
      expect(page).to have_text('Manage CEDAR')
    end
  end

  context :cedar_word_bank_index_path do
    it 'is not accessible by regular users' do
      sign_in
      visit cedar_word_bank_index_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit cedar_word_bank_index_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by tenant curators' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'curator', role_object: tenant, tenant_id: 'ucop'))
      visit cedar_word_bank_index_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by dryad admins' do
      sign_in(create(:user, role: 'admin'))
      visit cedar_word_bank_index_path
      expect(page).to have_text('Manage CEDAR')
    end
  end

  context :status_dashboard_path do
    it 'is not accessible by regular users' do
      sign_in
      visit status_dashboard_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit status_dashboard_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by data managers' do
      sign_in(create(:user, role: 'manager'))
      visit status_dashboard_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by super users', js: true do
      create(:external_dependency)
      sign_in(create(:user, role: 'superuser'))
      visit status_dashboard_path
      expect(page).to have_text('External dependency statuses')
    end
  end

  context :submission_queue_path do
    it 'is not accessible by regular users' do
      sign_in
      visit submission_queue_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit submission_queue_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by curators' do
      sign_in(create(:user, role: 'curator'))
      visit submission_queue_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by data managers', js: true do
      sign_in(create(:user, role: 'manager'))
      visit submission_queue_path
      expect(page).to have_text('Queue information')
    end

    it 'is accessible by super users', js: true do
      sign_in(create(:user, role: 'superuser'))
      visit submission_queue_path
      expect(page).to have_text('Queue information')
    end
  end

  context :zenodo_queue_path do
    it 'is not accessible by regular users' do
      sign_in
      visit zenodo_queue_path
      # User redirected
      expect(page).to have_text('My datasets')
    end

    it 'is not accessible by tenant admins' do
      tenant = create(:tenant_ucop)
      sign_in(create(:user, role: 'admin', role_object: tenant, tenant_id: 'ucop'))
      visit zenodo_queue_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by curators' do
      sign_in(create(:user, role: 'curator'))
      visit zenodo_queue_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is not accessible by data managers' do
      sign_in(create(:user, role: 'manager'))
      visit zenodo_queue_path
      # User redirected
      expect(page).to have_text('Admin dashboard')
    end

    it 'is accessible by super users' do
      sign_in(create(:user, role: 'superuser'))
      visit zenodo_queue_path
      expect(page).to have_text('Zenodo submission queue')
    end
  end

end
