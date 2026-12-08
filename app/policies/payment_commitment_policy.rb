class PaymentCommitmentPolicy < ApplicationPolicy

  def index?
    @user.min_manager?
  end

  def new?
    index?
  end

  def create?
    index?
  end

  def edit?
    index?
  end

  def update?
    index?
  end

  def draft_invoice?
    index?
  end

  def log?
    index?
  end
end
