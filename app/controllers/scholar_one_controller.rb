class ScholarOneController < ApplicationController

  def notification
    if params[:taskStatus]&.downcase == 'completed' && params[:subscriptionType]&.downcase == 'task_status_change'
      journal = ExternalIntegration.where("details->'$.site_name' = ?", params[:siteName]).first&.integrator
      head :ok and return if journal.nil?

      metadata = Integrations::ScholarOne.new(journal).manuscript_metadata(params[:submissionId])
      Manuscript::ScholarOneService.new(metadata).process
    end

    head :ok
  end
end
