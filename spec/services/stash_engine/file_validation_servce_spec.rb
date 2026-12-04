module StashEngine
  describe FileValidationService do
    include Mocks::Aws
    include Mocks::Salesforce

    let(:identifier) { create(:identifier) }
    let(:resource) { create(:resource, identifier: identifier, created_at: 1.minute.ago) }
    let(:resource2) { create(:resource, identifier: identifier, created_at: 30.seconds.ago) }
    let(:file) do
      create(:data_file, resource: resource, digest_type: 'md5', digest: '123456asfg', upload_file_size: 10, file_state: 'created',
                         original_filename: 'same_name.txt')
    end
    let(:sums) { double('Checksums', get_checksum: '123456asfg', input_size: 10) }

    subject(:service) { described_class.new(file: file) }

    before do
      mock_aws!
      mock_salesforce!

      allow(Stash::Checksums).to receive(:get_checksums).and_return(sums)
    end

    describe '#initialize' do
      it 'sets params' do
        instance = described_class.new(file: file)
        expect(instance.file).to eq(file)
      end
    end

    describe '#validate_file' do
      before do
        allow(Stash::Checksums).to receive(:get_checksums).and_return(sums)
      end

      it 'marks file as validated when checksum and size match' do
        start_time = Time.now.utc
        service.validate_file
        end_time = Time.now.utc

        expect(file.reload.validated_at).to be_present
        expect(file.reload.validated_at).to be_within(5).of(start_time)
        expect(file.reload.validated_at).to be_within(5).of(end_time)
      end

      it 'sends error mail when checksum mismatch' do
        allow(sums).to receive(:get_checksum).and_return('wrong')
        allow(StashEngine::NotificationMailer).to receive_message_chain(:file_validation_error, :deliver_now)
        service.validate_file

        expect(StashEngine::NotificationMailer).to have_received(:file_validation_error).with(file)
      end

      it 'sends error mail when checksum mismatch' do
        allow(sums).to receive(:input_size).and_return(11)
        allow(StashEngine::NotificationMailer).to receive_message_chain(:file_validation_error, :deliver_now)
        service.validate_file

        expect(StashEngine::NotificationMailer).to have_received(:file_validation_error).with(file)
      end
    end

    describe '#recreate_digests' do
      let(:sums) { double('Checksums', get_checksum: 'other', input_size: 10) }

      it 'updated file and marks it as validated when size patch' do
        expect do
          service.recreate_digests
        end.to change(file, :digest).to('other')
          .and change(file, :digest_type).to('sha-256')
          .and change(file, :validated_at)
        expect(file.reload.validated_at).not_to be_nil
      end

      context 'when file size does not match' do
        let(:sums) { double('Checksums', get_checksum: 'other', input_size: 11) }

        it 'sends error mail when checksum mismatch' do
          allow(StashEngine::NotificationMailer).to receive_message_chain(:file_validation_error, :deliver_now)

          expect { service.recreate_digests }.not_to(change { file })
          expect(StashEngine::NotificationMailer).to have_received(:file_validation_error).with(file)
        end
      end
    end

    describe '#copy_digests' do
      let!(:file) do
        create(:data_file, resource: resource, digest_type: 'md5', digest: '123456asfg', upload_file_size: 10, validated_at: 1.minute.ago,
                           file_state: 'created', upload_file_name: 'same_name.txt')
      end
      let(:copy_file) do
        create(:data_file, resource: resource2, digest_type: nil, digest: nil, upload_file_size: 12, validated_at: nil, file_state: 'copied',
                           upload_file_name: 'same_name.txt')
      end
      let(:resource3) { create(:resource, identifier: identifier, created_at: 15.seconds.ago) }
      let(:resource4) { create(:resource, identifier: identifier, created_at: 5.seconds.ago) }
      let(:resource5) { create(:resource, identifier: identifier) }
      let(:copy_file2) do
        create(:data_file, resource: resource2, digest_type: nil, digest: nil, upload_file_size: 12, validated_at: nil, file_state: 'copied',
                           upload_file_name: 'same_name.txt')
      end
      let(:delete_file) do
        create(:data_file, resource: resource3, digest_type: nil, digest: nil, upload_file_size: 12, validated_at: nil, file_state: 'deleted',
                           upload_file_name: 'same_name.txt')
      end
      let(:stop_file) do
        create(:data_file, resource: resource4, digest_type: nil, digest: nil, upload_file_size: 12, validated_at: nil, file_state: 'copied',
                           upload_file_name: 'same_name.txt')
      end

      before do
        resource.current_state = 'submitted'
        resource2.update(file_view: true)
        copy_file.reload
        copy_file2.reload
        delete_file.reload
        stop_file.reload
      end

      it 'updated file and marks it as validated when size patch' do
        expect do
          service.copy_digests
          copy_file.reload
          copy_file2.reload
          delete_file.reload
          stop_file.reload
        end.to change(copy_file, :digest).to('123456asfg')
          .and change(copy_file, :digest_type).to('md5')
          .and change(copy_file, :upload_file_size).to(10)
          .and change(copy_file, :validated_at)
          .and change(copy_file2, :digest).to('123456asfg')
          .and change(copy_file2, :digest_type).to('md5')
          .and change(copy_file2, :upload_file_size).to(10)
          .and change(copy_file2, :validated_at)
          .and not_change(delete_file, :digest)
          .and not_change(delete_file, :digest_type)
          .and not_change(delete_file, :validated_at)
          .and not_change(delete_file, :upload_file_size)
          .and not_change(stop_file, :digest)
          .and not_change(stop_file, :digest_type)
          .and not_change(stop_file, :validated_at)
          .and not_change(stop_file, :upload_file_size)
      end

      context 'when file digests match' do
        let(:file) do
          create(:data_file, resource: resource2, digest_type: nil, digest: '123456asfg',
                             upload_file_size: 10, validated_at: nil, file_state: 'copied',
                             upload_file_name: 'same_name.txt')
        end

        it 'does not update file' do
          expect { service.recreate_digests }.not_to(change { file })
        end
      end
    end
  end
end
