class CedarController < ApplicationController
  include StashEngine::SharedController
  include StashEngine::SharedSecurityController

  # Since the CEDAR form doesn't know about Rails, we don't use the default Rails CSRF validation.
  # Instead we pass the CSRF token as an "info" value in the form, and validate it explicitly in the save method
  skip_before_action :verify_authenticity_token, only: [:save]
  before_action :ajax_require_unsubmitted, only: %i[save delete]
  before_action :require_user_login, only: %i[check save delete metadata]
  before_action :require_min_app_admin, only: :report

  helper StashEngine::AdminHelper

  def json_config
    json_output = {
      sampleTemplateLocationPrefix: '/cedar/',
      loadSampleTemplateName: "#{params[:template]}#{"/#{params[:resource_id]}" if params.key?(:viewer)}",
      readOnlyMode: params.key?(:viewer),
      hideEmptyFields: params.key?(:viewer),

      terminologyIntegratedSearchUrl: 'https://terminology.metadatacenter.org/bioportal/integrated-search',

      showSampleTemplateLinks: false,
      expandedSampleTemplateLinks: false,
      showTemplateRenderingRepresentation: false,
      expandedTemplateRenderingRepresentation: false,
      showInstanceDataCore: false,
      expandedInstanceDataCore: false,
      showMultiInstanceInfo: false,
      expandedMultiInstanceInfo: false,
      showAllMultiInstanceValues: false,
      showInstanceDataFull: false,
      expandedInstanceDataFull: false,
      showTemplateSourceData: false,
      expandedTemplateSourceData: false,

      showHeader: false,
      showFooter: false,

      defaultLanguage: 'en',
      fallbackLanguage: 'en',

      collapseStaticComponents: false,
      showStaticText: !params.key?(:viewer)
    }

    respond_to do |format|
      format.any { render json: json_output }
    end
  end

  def check
    abstract = resource.descriptions.type_abstract.first&.description
    journal = resource.resource_publication&.publication_name
    search_string = [resource.title, abstract, journal, resource.subjects&.map(&:subject)].flatten.reject(&:blank?).join(' ')
    group = nil
    CedarWordBank.all.each do |bank|
      re = Regexp.new(bank.keywords, 'i')
      group = bank and break if re.match?(search_string)
    end
    templates = group&.cedar_templates&.select(:id, :title) || []
    templates |= CedarTemplate.where(id: resource.cedar_json.template_id)&.select(:id, :title) if resource.cedar_json.present?
    render json: { check: templates.present?, templates: templates }.to_json
  end

  def template
    render json: CedarTemplate.find_by(id: params[:id]).template
  end

  def metadata
    render json: resource.cedar_json.json
  end

  def save
    render json: { error: 'resource-not-found' }.to_json, status: 404 unless resource.present?
    if resource.cedar_json.present?
      resource.cedar_json.update(json_params)
    else
      resource.create_cedar_json(json_params)
    end
    render json: resource.cedar_json.as_json
  end

  def delete
    render json: { error: 'resource-not-found' }.to_json, status: 404 and return unless resource.present? && resource.cedar_json.present?

    resource.cedar_json.destroy
    render json: { message: 'CEDAR file destroyed' }
  end

  def preview
    @template = resource.cedar_json.cedar_template
    render template: 'stash_engine/downloads/preview_cedar', formats: [:js]
  end

  def report
    respond_to do |format|
      format.csv do
        datasets = StashEngine::Resource.latest_per_dataset.joins(:cedar_json)
        helpers.csv_headers('DryadCEDARReport')
        self.response_body = Enumerator.new do |rows|
          rows << ['DOI', 'Publication date', 'CEDAR report title', 'CEDAR report ID'].to_csv(row_sep: "\r\n")
          datasets.each do |r|
            rows << [r.identifier_value, r.identifier.publication_date&.to_date, r.cedar_json.cedar_template&.title,
                     r.cedar_json.cedar_template&.id].to_csv(row_sep: "\r\n")
          end
        end
      end
    end
  end

  private

  def resource
    @resource ||= StashEngine::Resource.find(params[:resource_id])
  end

  def json_params
    j = params.permit(:json, :template_id)
    j[:json] = JSON.parse(j[:json])
    j
  end
end
