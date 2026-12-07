import React from 'react';
import {formatCost} from '../CalculateFees';

const Receipt = ({fees}) => {
  if (!fees.dpc_sponsored) return null

  return (
    <>
      <p>Your fee breakdown is as follows:</p>
      <div className="table-wrapper" style={{textAlign: 'center'}}>
        <table style={{margin: '0 auto'}}>
          <caption style={{fontSize: '.98rem'}}>All Dryad fees are set on a cost-recovery basis.</caption>
          <thead>
            <tr>
              <td></td>
              <th scope="col">Data Publishing Charge</th>
              <th scope="col">Large Data Fee</th>
            </tr>
          </thead>
          <tbody>
            <tr>
              <th scope="row">Dryad fees</th>
              <td>{formatCost(fees.dpc_sponsored)}</td>
              <td>{formatCost(fees.storage_fee_total)}</td>
            </tr>
            <tr>
              <th scope="row">Sponsor credit</th>
              <td>-{formatCost(fees.dpc_sponsored)}</td>
              <td>-{formatCost(fees.storage_fee_sponsored)}</td>
            </tr>
            <tr>
              <th scope="row">Already paid</th>
              <td></td>
              <td>-{formatCost(fees.already_paid)}</td>
            </tr>
            <tr>
              <th scope="row">Amount due</th>
              <td></td>
              <td>{formatCost(fees.storage_fee)}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </>
  )
}

export default Receipt;