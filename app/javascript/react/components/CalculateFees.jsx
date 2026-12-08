import React from 'react';
import {formatSizeUnits} from '../../lib/utils';
import {ExitIcon} from './ExitButton';
import {useStore} from '../shared/store';

export const formatCost = (num) => num.toLocaleString('en-US', {style: 'currency', currency: 'USD'})

export default function CalculateFees({resource}) {
  const {storeState: {fees, dpc}} = useStore();
  const ppr = resource.hold_for_peer_review;
  const paid = !!resource.identifier.last_invoiced_file_size;

  /* eslint-disable max-len */
  if (paid && !fees.ppr_discount && fees.storage_fee_label) {
    return (
      <>
        {resource.identifier.last_invoiced_file_size ? (
          <p>This dataset has been previously submitted and the <a href="/costs" target="blank">{fees.storage_fee_label}<ExitIcon /></a> has been paid for {formatSizeUnits(resource.identifier.last_invoiced_file_size)}.</p>
        ) : (
          <p>The <a href="/costs" target="blank">{fees.storage_fee_label}<ExitIcon /></a> has been waived for this {formatSizeUnits(resource.total_file_size)} dataset.</p>
        )}
        {fees.total ? (
          <p>
            {resource.total_file_size === resource.identifier.last_invoiced_file_size ? 
              'Since the dataset sponsorship has changed, '
              :
              <>Since the dataset size has increased to {formatSizeUnits(resource.total_file_size)}, </>
            }
              submitting this new version will come with an additional charge of <b>{fees.storage_fee.toLocaleString('en-US', {style: 'currency', currency: 'USD'})}</b>.
          </p>
        ) : null}
        {ppr && (
          <p>Additional charges may be due at submission for curation and publication, dependant on the final dataset size.</p>
        )}
      </>
    );
  }

  if (ppr && fees.ppr_discount) {
    return (
      <p>The <b>{(50).toLocaleString('en-US', {style: 'currency', currency: 'USD'})}</b> Private for Peer Review Fee
        has been paid. The remainder of the <a href="/costs" target="blank">{fees.storage_fee_label}<ExitIcon /></a> is due at
        submission for curation and publication.</p>
    );
  }

  if (fees.total && fees.storage_fee) {
    return (
      <>
        <p>This {formatSizeUnits(resource.total_file_size)} dataset has a <a href="/costs" target="blank">{fees.storage_fee_label}<ExitIcon /></a> of <b>{formatCost(fees.storage_fee)}</b>{fees.ppr_discount && <> minus the previously paid Private for Peer Review Fee, requiring payment of <b>{formatCost(fees.invoice_fee ? fees.total - fees.invoice_fee : fees.total)}</b></>}.</p>
        {dpc.can_pay_ppr_fee && <p>You may choose to pay only <b>{formatCost(50)}</b>, with the remainder due at the end of the peer review period. The Private for Peer Review Fee is nonrefundable.</p>}
      </>
    );
  }

  /* eslint-enable max-len */
  return null;
}
