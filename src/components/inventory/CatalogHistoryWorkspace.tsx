import { useEffect, useRef, useState } from 'react';
import { apiClient, type CatalogHistoryEvent } from '../../services/apiClient';
import type { HistoryPage } from '../../types/history';
import { formatBasisPoints, formatMinorMoneyText } from '../../utils/money';
import { HistoryNavigation } from '../common/HistoryNavigation';

const labels: Record<string, string> = {
  'catalog.product.create': 'Item created', 'catalog.product.update': 'Item edited',
  'catalog.product.set_active': 'Item availability changed', 'catalog.product.change_kind': 'Item type changed',
  'catalog.category.create': 'Category created', 'catalog.category.created': 'Category created from item metadata',
  'catalog.category.update': 'Category renamed', 'catalog.category.set_active': 'Category availability changed',
  'catalog.category.merge': 'Categories merged', 'catalog.import.apply': 'Reviewed CSV import applied',
};

const metadataFields = [
  ['name', 'name', 'Item name'], ['selling_price_minor', 'sellingPriceMinor', 'Selling price'],
  ['cost_price_minor', 'costPriceMinor', 'Reference cost'], ['tax_rate_bps', 'taxRateBps', 'Tax rate'],
  ['category', 'category', 'Category'], ['barcode', 'barcode', 'Barcode'], ['reorder_level', 'reorderLevel', 'Reorder level'],
] as const;

function displayValue(value: unknown, field: string, currency: string): string {
  if (value === null || value === undefined || value === '') return '—';
  const text = String(value);
  if (field.endsWith('PriceMinor') && /^-?\d+$/.test(text)) return formatMinorMoneyText(text, currency);
  if (field === 'taxRateBps' && /^\d+$/.test(text)) return `${formatBasisPoints(text)}%`;
  return text;
}

function EventDetails({ event, currency }: { event: CatalogHistoryEvent; currency: string }) {
  const { details } = event;
  const before = details.before as Record<string, unknown> | undefined;
  const after = details.after as Record<string, unknown> | undefined;
  return <div className="space-y-2 text-sm text-zinc-300">
    {typeof details.reason === 'string' && <p>{details.reason}</p>}
    {before && after && <dl className="space-y-2">{metadataFields.filter(([oldKey, newKey]) => String(before[oldKey] ?? '') !== String(after[newKey] ?? '')).map(([oldKey, newKey, name]) => <div key={newKey}><dt className="text-xs text-zinc-400">{name}</dt><dd>{displayValue(before[oldKey], newKey, currency)} → {displayValue(after[newKey], newKey, currency)}</dd></div>)}</dl>}
    {typeof details.beforeName === 'string' && typeof details.name === 'string' && <p>{details.beforeName} → {details.name}</p>}
    {typeof details.beforeKind === 'string' && typeof details.itemKind === 'string' && <p>{details.beforeKind} → {details.itemKind}</p>}
    {typeof details.active === 'boolean' && event.action.endsWith('set_active') && <p>{details.active ? 'Restored' : 'Archived'}</p>}
    {event.action === 'catalog.import.apply' && <p>{String(details.createdCount ?? 0)} created · {String(details.updatedCount ?? 0)} updated · {String(details.unchangedCount ?? 0)} unchanged</p>}
    {typeof details.name === 'string' && !details.beforeName && <p>{details.name}</p>}
  </div>;
}

export function CatalogHistoryWorkspace() {
  const session = apiClient.getSession()!;
  const [events, setEvents] = useState<CatalogHistoryEvent[]>([]);
  const [page, setPage] = useState<HistoryPage>();
  const [query, setQuery] = useState('');
  const [busy, setBusy] = useState(true);
  const [error, setError] = useState('');
  const pending = useRef<AbortController | null>(null);
  const load = async (search = query, append = false) => {
    pending.current?.abort();
    const controller = new AbortController(); pending.current = controller;
    setBusy(true); setError('');
    try {
      const result = await apiClient.listCatalogHistory(controller.signal, { q: search, after: append ? page?.nextCursor ?? undefined : undefined });
      if (controller.signal.aborted) return;
      setEvents(previous => append ? [...previous, ...result.events] : result.events);
      setPage(result.page); setQuery(search);
    } catch (cause) {
      if (!controller.signal.aborted) setError(cause instanceof Error ? cause.message : 'Catalog history could not be loaded.');
    } finally { if (!controller.signal.aborted) setBusy(false); }
  };
  useEffect(() => { void load(); return () => pending.current?.abort(); }, []);
  return <section aria-label="Catalog change history" className="space-y-3 rounded-xl border border-zinc-800 bg-zinc-950 p-4">
    <header className="flex items-center justify-between gap-3"><div><h2 className="font-semibold">Catalog change history</h2><p className="mt-1 text-xs text-zinc-400">Recorded item, category and applied import changes for this outlet.</p></div><button type="button" disabled={busy} onClick={() => void load()} className="min-h-11 rounded-lg border border-zinc-700 px-3 text-sm disabled:opacity-50">Refresh history</button></header>
    {error && <p role="alert" className="text-sm text-rose-300">{error}</p>}
    {busy && <p role="status" className="text-sm text-zinc-400">Loading history…</p>}
    {!busy && !error && events.length === 0 && <p className="text-sm text-zinc-400">No recorded changes match this history.</p>}
    {events.map(event => <article key={event.id} className="space-y-2 rounded-lg border border-zinc-800 p-3"><div className="flex flex-wrap justify-between gap-2"><strong>{labels[event.action] ?? 'Catalog change'}</strong><time className="text-xs text-zinc-400" dateTime={event.timestamp}>{new Date(event.timestamp).toLocaleString(undefined, { timeZone: session.outlet.timeZone })}</time></div><p className="text-xs text-zinc-400">{event.actorName ?? 'Unknown operator'}{event.itemName ? ` · ${event.itemName}` : ''}{event.sku ? ` · ${event.sku}` : ''}</p><EventDetails event={event} currency={session.tenant.currency} /></article>)}
    <HistoryNavigation page={page} loaded={events.length} busy={busy} onMore={() => void load(query, true)} onSearch={search => void load(search)} label="catalog history" />
  </section>;
}
