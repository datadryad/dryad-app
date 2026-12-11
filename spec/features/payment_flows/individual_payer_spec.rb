RSpec.feature 'Individual user PaymentFlows', type: :feature, js: true do
  include DatasetHelper
  include PaymentsHelper
  include Mocks::RSolr
  include Mocks::Aws
  include Mocks::DataFile
  include Mocks::Stripe
  include Mocks::Salesforce

  let(:tenant) { create(:tenant) }
  let(:user) { create(:user, tenant: tenant) }
  let(:resource_file_size) { 10 }

  before do
    mock_solr_frontend!
    mock_aws!
    mock_file_content!
    mock_stripe!
    mock_salesforce!

    sign_in(user)
    start_new_dataset
  end

  context 'on first version' do
    context 'payment value' do
      before do
        build_min_dataset(resource_file_size: resource_file_size)
      end

      it 'user pays DPC' do
        expect(page).to have_content('This 10 B dataset has a Data Publishing Charge of $150.00')
        expect(page).not_to have_content('Payment for this submission is currently sponsored by')
      end

      context 'larger dataset' do
        let(:resource_file_size) { 53_200_000_000 }

        it 'user pays larger DPC based on file size' do
          expect(page).to have_content('This 53.2 GB dataset has a Data Publishing Charge of $808.00')
          expect(page).not_to have_content('Payment for this submission is currently sponsored by')
        end
      end
    end

    context 'when submitting' do
      before do
        build_full_dataset(resource_file_size: '53_200_000_000')
      end

      let(:identifier) { StashEngine::Identifier.last }

      it 'user pays and no LDF sponsored payment log is created' do
        pays_and_no_ldf
      end
    end
  end

  describe 'on second version' do
    let(:last_invoiced_file_size) { 34 }
    let(:resource_file_size) { 10 }
    let!(:identifier) do
      create(:identifier, last_invoiced_file_size: last_invoiced_file_size, license_id: :cc0)
    end
    let(:resource) do
      create(:resource, identifier: identifier, user: user, accepted_agreement: true,
                        created_at: 1.minute.ago, total_file_size: last_invoiced_file_size)
    end

    before do
      create(:resource_payment, resource: resource, status: :paid, amount: 150)
      create(:description, resource: resource, description_type: 'technicalinfo')
      create(:description, resource: resource, description_type: 'hsi_statement', description: nil)
      create(:description, resource: resource, description_type: 'abstract', description: 'Abstract')
      create(:data_file, resource: resource, download_filename: 'file1.txt', file_state: 'created', upload_file_size: 1000)
      create(:data_file, resource: resource, download_filename: 'README.md', file_state: 'created', upload_file_size: 100)

      CurationService.new(user: user, resource: resource, status: 'queued').process
      resource.current_state = :submitted

      identifier.reload
      resource.reload

      click_link 'My datasets'
      click_button 'Revise submission'
    end

    context 'payment value' do
      context 'when nothing changes' do
        it 'individual user does not pay and no LDF sponsored payment log is created' do
          unsponsored_no_fee
          no_ldf
        end
      end

      context 'when files are added' do
        before do
          upload_file(size: resource_file_size)
          click_button 'Preview changes'
        end

        context 'and tier is not exceeded' do
          it 'individual user does not pay and no LDF sponsored payment log is created' do
            unsponsored_no_fee
            no_ldf
          end
        end

        context 'and tier is exceeded' do
          let(:resource_file_size) { 20_000_000_000 }

          it 'individual user must pay and no LDF sponsored payment log is created' do
            unsponsored_with_fee('20 GB', '370.00')
            pays_and_no_ldf
          end
        end
      end
    end
  end
end
