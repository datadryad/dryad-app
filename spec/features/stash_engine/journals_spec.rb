RSpec.feature 'Journals', type: :feature do

  context :journals do

    before(:each) do
      create(:tenant)
      3.times { @journal = create(:journal) }
      @system_admin = create(:user, role: 'manager')
      sign_in(@system_admin, false)
    end

    it 'adds a new journal', js: true do
      visit journals_path
      click_button 'Add new'
      expect(page).to have_content('Enter a new journal')
      within(:css, '#genericModalDialog') do
        fill_in 'title', with: 'Test journal entry'
        find('#issn').set('1111-4444')
        find('input[name=commit]').click
      end
      expect(page).to have_content 'Test journal entry'
      expect(StashEngine::Journal.all.length).to eql(4)
    end

    it 'shows an error', js: true do
      visit journals_path
      click_button 'Add new'
      expect(page).to have_content('Enter a new journal')
      within(:css, '#genericModalDialog') do
        fill_in 'title', with: 'Test journal entry'
        find('#issn').set('BAD-ONE')
        find('input[name=commit]').click
      end
      expect(page).to have_content 'ISSN BAD-ONE format is invalid'
    end

    it 'allows filtering by sponsor', js: true do
      org = create(:journal_organization)
      journal = create(:journal)
      journal.update(sponsor_id: org.id)
      visit journals_path
      expect(page).to have_content(@journal.title)
      select org.name, from: 'sponsor'
      click_on 'Search'
      expect(page).to have_content(journal.title)
      expect(page).not_to have_content(@journal.title)
    end

    it 'allows changing ISSNs as a system admin', js: true do
      visit journal_path(@journal)
      expect(page).to have_content(@journal.title)
      within(:css, "form[action=\"#{edit_journal_path(id: @journal.id)}\"]") do
        find('button').click
      end
      within(:css, '#genericModalDialog') do
        find('#issn').set('1111-2222')
        find('input[name=commit]').click
      end
      expect(page).to have_text('1111-2222')
      changed = StashEngine::Journal.find(@journal.id)
      expect(changed.issn_array).to include('1111-2222')
    end

    it 'allows changing ppr default as a system admin', js: true do
      visit journal_path(@journal)
      expect(page).to have_content(@journal.title)
      within(:css, "form[action=\"#{edit_journal_path(id: @journal.id)}\"]") do
        find('button').click
      end
      within(:css, '#genericModalDialog') do
        find('#default_to_ppr').click
        find('input[name=commit]').click
      end
      expect(page).to have_text("Default to PPR:\ntrue")
      changed = StashEngine::Journal.find(@journal.id)
      expect(changed.default_to_ppr).to be true
    end

    it 'allows changing sponsor as a system admin', js: true do
      org = create(:journal_organization)
      visit journal_path(@journal)
      expect(page).to have_content(@journal.title)
      within(:css, "form[action=\"#{edit_journal_path(id: @journal.id)}\"]") do
        find('button').click
      end
      within(:css, '#genericModalDialog') do
        find("#sponsor_id option[value='#{org.id}']").select_option
        find('input[name=commit]').click
      end
      expect(page).to have_text(org.name)
      changed = StashEngine::Journal.find(@journal.id)
      expect(changed.sponsor_id).to be org.id
    end

    it 'allows adding a flag as a system admin', js: true do
      visit journal_path(@journal)
      expect(page).to have_content(@journal.title)
      within(:css, "form[action=\"#{edit_journal_path(id: @journal.id)}\"]") do
        find('button').click
      end
      within(:css, '#genericModalDialog') do
        check 'Flag'
        fill_in 'note', with: 'Test flag note'
        find('input[name=commit]').click
      end
      expect(page).to have_text('Test flag note')
      changed = StashEngine::Journal.find(@journal.id)
      expect(changed.flag.note).to eq('Test flag note')
    end

    it 'allows adding data review workflow', js: true do
      visit journal_path(@journal)
      expect(page).to have_content(@journal.title)
      within(:css, "form[action=\"#{edit_journal_path(id: @journal.id)}\"]") do
        find('button').click
      end
      within(:css, '#genericModalDialog') do
        find('#data_workflow').set('Step 1')
        find('input[name=commit]').click
      end
      expect(page).to have_text('Step 1')
      changed = StashEngine::Journal.find(@journal.id)
      expect(changed.data_workflow).to include('Step 1')
    end

  end
end
