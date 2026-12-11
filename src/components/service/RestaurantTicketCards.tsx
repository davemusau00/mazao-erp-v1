import type { RestaurantOrderTicket, RestaurantTicketState } from '../../types/restaurantOrders';
import { formatDecimalQuantity } from '../../utils/money';

const nextState:Partial<Record<RestaurantTicketState,{status:'ACKNOWLEDGED'|'PREPARING'|'READY';label:string}>>={
  NEW:{status:'ACKNOWLEDGED',label:'Acknowledge ticket'},
  ACKNOWLEDGED:{status:'PREPARING',label:'Start preparation'},
  PREPARING:{status:'READY',label:'Mark ready'},
} as const;

export function RestaurantTicketCards({tickets,timeZone,onAdvance,onServe,onVoidRequest,onVoidApprove,busyTicket,actionsDisabled=false}:{tickets:RestaurantOrderTicket[];timeZone:string;onAdvance?:(ticket:RestaurantOrderTicket)=>void;onServe?:(ticket:RestaurantOrderTicket)=>void;onVoidRequest?:(ticket:RestaurantOrderTicket)=>void;onVoidApprove?:(ticket:RestaurantOrderTicket)=>void;busyTicket?:string;actionsDisabled?:boolean}){
  return <div className="grid gap-3 lg:grid-cols-2">{tickets.map(ticket=><article key={ticket.id} className="min-w-0 space-y-3 rounded-xl border border-zinc-700 bg-zinc-950 p-4">
    <div>
      <p className="text-xs font-semibold uppercase tracking-wide text-blue-300">{ticket.type==='ADD_ON'?'Add-on':'New'} {ticket.stationKind==='BAR'?'bar':'kitchen'} ticket</p>
      <h3 className="mt-1 break-words text-lg font-semibold">{ticket.stationName}</h3>
      <p className="mt-1 text-sm text-zinc-300">{ticket.snapshot.tableName??'Takeaway / counter'} &middot; {ticket.snapshot.serviceLabel}</p>
      <p className="mt-1 text-xs text-zinc-400">{new Date(ticket.snapshot.firedAt).toLocaleString(undefined,{timeZone})} &middot; {ticket.snapshot.waiter.name}</p>
      <p className="mt-2 inline-flex rounded-full border border-zinc-600 px-3 py-1 text-xs font-semibold" aria-label={`Preparation status ${ticket.status.replace('_',' ')}`}>{ticket.status.replace('_',' ')}</p>
      {ticket.stateActorName&&<p className="mt-1 text-xs text-zinc-500">Last updated by {ticket.stateActorName} at {new Date(ticket.stateChangedAt).toLocaleTimeString(undefined,{timeZone})}</p>}
    </div>
    {ticket.snapshot.orderInstructions&&<p className="break-words rounded-lg border border-amber-900 p-2 text-sm text-amber-100">{ticket.snapshot.orderInstructions}</p>}
    <ul className="space-y-3">{ticket.snapshot.lines.map(line=><li key={line.lineId} className="border-t border-zinc-800 pt-3"><p className="break-words font-semibold">{formatDecimalQuantity(line.quantity)} &times; {line.preparationLabel||line.name}</p>{line.preparationInstructions&&<p className="mt-1 break-words text-sm text-zinc-300">{line.preparationInstructions}</p>}{line.modifiers.length>0&&<p className="mt-1 break-words text-sm text-amber-100">{line.modifiers.join(' · ')}</p>}{line.instructions&&<p className="mt-1 break-words text-sm text-amber-100">{line.instructions}</p>}</li>)}</ul>
    {(ticket.status==='VOID_REQUESTED'||ticket.status==='VOIDED')&&<p role={ticket.status==='VOID_REQUESTED'?'alert':'status'} className="rounded-lg border border-amber-800 p-3 text-sm text-amber-100">{ticket.status==='VOID_REQUESTED'?'Void requested':'Void approved'}: {ticket.voidRequestReason||ticket.stateReason}{ticket.status==='VOIDED'&&ticket.stateReason&&<span className="mt-1 block">Manager note: {ticket.stateReason}</span>}</p>}
    <p className="text-xs text-zinc-400">The server records preparation and waiter handoff. Check the station print queue for paper output.</p>
    <div className="flex flex-wrap gap-2">{onAdvance&&nextState[ticket.status]&&<button type="button" className="min-h-11 rounded-lg border border-blue-700 bg-blue-950 px-4 py-2 text-sm font-semibold text-blue-100 disabled:opacity-50" disabled={actionsDisabled||busyTicket===ticket.id} onClick={()=>onAdvance(ticket)}>{busyTicket===ticket.id?'Saving preparation status...':nextState[ticket.status]!.label}</button>}
      {onServe&&ticket.status==='READY'&&<button type="button" className="min-h-11 rounded-lg border border-emerald-700 bg-emerald-950 px-4 py-2 text-sm font-semibold text-emerald-100 disabled:opacity-50" disabled={actionsDisabled||busyTicket===ticket.id} onClick={()=>onServe(ticket)}>{busyTicket===ticket.id?'Confirming handoff...':'Confirm served to guest'}</button>}
      {onVoidRequest&&['NEW','ACKNOWLEDGED','PREPARING','READY'].includes(ticket.status)&&<button type="button" className="min-h-11 rounded-lg border border-rose-900 px-4 py-2 text-sm font-semibold text-rose-200 disabled:opacity-50" disabled={actionsDisabled||busyTicket===ticket.id} onClick={()=>onVoidRequest(ticket)}>Request ticket void</button>}
      {onVoidApprove&&ticket.status==='VOID_REQUESTED'&&<button type="button" className="min-h-11 rounded-lg border border-rose-700 bg-rose-950 px-4 py-2 text-sm font-semibold text-rose-100 disabled:opacity-50" disabled={actionsDisabled||busyTicket===ticket.id} onClick={()=>onVoidApprove(ticket)}>{busyTicket===ticket.id?'Approving void...':'Approve ticket void'}</button>}
    </div>
    <details className="text-xs text-zinc-500"><summary className="min-h-11 cursor-pointer py-3">Ticket support references</summary><p className="break-all">Ticket: {ticket.id}</p><p className="mt-1 break-all">Batch: {ticket.batchId}</p><p className="mt-1 break-all">Document hash: {ticket.documentHash}</p></details>
  </article>)}</div>;
}
