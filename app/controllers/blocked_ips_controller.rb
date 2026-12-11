class BlockedIpsController < StashEngine::ApplicationController
  before_action :set_blocked_ip, only: %i[edit update destroy block unblock]

  def index
    @blocked_ips = authorize BlockedIp.order(ip: :asc)
  end

  def new
    authorize @blocked_ip = BlockedIp.new
    respond_to(&:js)
  end

  def create
    authorize BlockedIp
    @blocked_ip = BlockedIp.new(blocked_ip_params)

    if @blocked_ip.save
      flash[:notice] = 'IP successfully added.'
      @reload = true
      respond_to(&:js)
    else
      @error_message = @blocked_ip.errors.full_messages.flatten.to_sentence
      render 'stash_engine/shared/update_error' and return
    end
  end

  def edit
    authorize @blocked_ip
    respond_to(&:js)
  end

  def update
    authorize @blocked_ip
    if @blocked_ip.update(blocked_ip_params)
      flash[:notice] = 'Blocked IP successfully updated.'
      @reload = true
      respond_to(&:js)
    else
      @error_message = @blocked_ip.errors.messages.values.flatten.to_sentence
      render 'stash_engine/shared/update_error' and return
    end
  end

  def destroy
    authorize @blocked_ip
    @blocked_ip.destroy!

    redirect_to blocked_ips_path, notice: 'IP successfully removed from the blocklist.'
  end

  def unblock
    authorize @blocked_ip
    @blocked_ip.update!(enabled: false)

    redirect_to blocked_ips_path, notice: 'IP successfully unblocked.'
  end

  def block
    authorize @blocked_ip
    @blocked_ip.update!(enabled: true)

    redirect_to blocked_ips_path, notice: 'IP successfully blocked.'
  end

  private

  def set_blocked_ip
    @blocked_ip = BlockedIp.find(params[:id])
  end

  def blocked_ip_params
    params.require(:blocked_ip).permit(:ip, :reason)
  end
end
