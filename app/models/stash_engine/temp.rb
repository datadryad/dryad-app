module StashEngine
  module Temp
    class Resource
      attr_accessor :id, :total_file_size, :tenant, :journal

      def resource_type
        OpenStruct.new(resource_type: 'dataset')
      end

      def hold_for_peer_review
        false
      end

      def identifier
        id = StashEngine::Temp::Identifier.new
        id.latest_resource = self
        id.journal = journal
        id
      end

      def contributors
        []
      end

      def authors
        []
      end
    end

    class Identifier
      include StashEngine::PaymentMethods
      include StashEngine::Limits

      attr_accessor :latest_resource, :journal

      def last_invoiced_file_size
        nil
      end

      def old_payment_system
        false
      end

      def old_payment_system?
        false
      end

      def dpc_payment
        nil
      end

      def payments
        StashEngine::Temp::Payments.new
      end

      def sponsored_payment_logs
        SponsoredPaymentLog.none
      end
    end

    class Payments
      def ppr_paid
        self
      end

      def paid
        self
      end

      def where
        self
      end

      def sum(_key)
        0
      end

      def not(_resource_id)
        []
      end
    end
  end
end
