import type { BackendProduct } from '../services/apiClient';
import { catalogItemKind, isStockTracked } from '../types/catalog';
import { safeCsvCell } from './csv';
import { formatBasisPoints, minorToMoneyInput } from './money';

export type CatalogStockState = 'available' | 'low' | 'empty' | 'unavailable' | 'nonstock';

function quantityMicros(value: string): bigint {
  const [whole, fraction = ''] = value.split('.');
  const sign = value.startsWith('-') ? -1n : 1n;
  return BigInt(whole) * 1000000n + sign * BigInt(fraction.padEnd(6, '0'));
}

export function catalogStockState(product: BackendProduct): CatalogStockState {
  if (!isStockTracked(product)) return 'nonstock';
  if (product.quantity === null) return 'unavailable';
  const quantity = quantityMicros(product.quantity);
  if (quantity <= 0n) return 'empty';
  return quantity <= quantityMicros(product.reorderLevel ?? '0') ? 'low' : 'available';
}

export const catalogStockLabels: Record<CatalogStockState, string> = {
  available: 'In stock', low: 'Low stock', empty: 'Out of stock', unavailable: 'Stock unavailable', nonstock: 'Nonstock item',
};

function csv(rows: Array<Array<string | number>>): string {
  return rows.map(row => row.map(safeCsvCell).join(',')).join('\r\n') + '\r\n';
}

/** Export the authorized outlet snapshot, including current metadata and stock; no opening-stock fields. */
export function catalogSnapshotCsv(items: BackendProduct[]): string {
  return csv([
    ['sku', 'name', 'itemKind', 'category', 'barcode', 'baseUnit', 'currency', 'sellingPrice', 'costPrice', 'taxRatePercent', 'reorderLevel', 'stockQuantity', 'inventoryValue', 'status', 'productVersion'],
    ...items.map(item => [
      item.sku, item.name, catalogItemKind(item), item.category ?? '', item.barcode ?? '', item.unit, item.currency,
      minorToMoneyInput(item.sellingPriceMinor, item.currency), item.costPriceMinor === undefined ? '' : minorToMoneyInput(item.costPriceMinor, item.currency),
      formatBasisPoints(item.taxRateBps), item.reorderLevel ?? '', item.quantity ?? '',
      item.inventoryValueMinor == null ? '' : minorToMoneyInput(item.inventoryValueMinor, item.currency),
      item.active === false ? 'ARCHIVED' : 'ACTIVE', item.productVersion ?? '',
    ]),
  ]);
}

/** Fill proposed prices only after review. Use the ordinary CSV upsert workflow with SKU and sellingPrice mapped. */
export function catalogPriceTemplateCsv(items: BackendProduct[]): string {
  return csv([
    ['sku', 'currentName', 'currency', 'currentSellingPrice', 'sellingPrice'],
    ...items.filter(item => item.active !== false).map(item => [item.sku, item.name, item.currency, minorToMoneyInput(item.sellingPriceMinor, item.currency), '']),
  ]);
}
