-- Read-only control query. The release inspector runs it in a repeatable-read snapshot.
SELECT 'identity.tenantCount', count(*)::text FROM core.tenants
UNION ALL SELECT 'identity.outletCount', count(*)::text FROM core.outlets
UNION ALL SELECT 'identity.userCount', count(*)::text FROM identity.users
UNION ALL SELECT 'identity.membershipCount', count(*)::text FROM identity.memberships
UNION ALL SELECT 'identity.deviceCount', count(*)::text FROM identity.devices
UNION ALL SELECT 'catalog.productCount', count(*)::text FROM catalog.products
UNION ALL SELECT 'catalog.importBatchCount', count(*)::text FROM catalog.product_import_batches
UNION ALL SELECT 'inventory.balanceCount', count(*)::text FROM inventory.balances
UNION ALL SELECT 'inventory.balanceQuantity', coalesce(sum(quantity), 0)::text FROM inventory.balances
UNION ALL SELECT 'inventory.balanceValueMinor', coalesce(sum(inventory_value_minor), 0)::text FROM inventory.balances
UNION ALL SELECT 'inventory.movementCount', count(*)::text FROM inventory.movements
UNION ALL SELECT 'inventory.movementQuantity', coalesce(sum(quantity_delta), 0)::text FROM inventory.movements
UNION ALL SELECT 'inventory.stockCountCount', count(*)::text FROM inventory.stock_counts
UNION ALL SELECT 'inventory.stockCountLineCount', count(*)::text FROM inventory.stock_count_lines
UNION ALL SELECT 'inventory.shortfallCount', count(*)::text FROM inventory.sale_shortfalls
UNION ALL SELECT 'inventory.shortfallQuantity', coalesce(sum(quantity), 0)::text FROM inventory.sale_shortfalls
UNION ALL SELECT 'commerce.shiftCount', count(*)::text FROM commerce.shifts
UNION ALL SELECT 'commerce.orderCount', count(*)::text FROM commerce.orders
UNION ALL SELECT 'commerce.orderTotalMinor', coalesce(sum(total_minor), 0)::text FROM commerce.orders
UNION ALL SELECT 'commerce.orderLineCount', count(*)::text FROM commerce.order_lines
UNION ALL SELECT 'commerce.paymentCount', count(*)::text FROM commerce.payments
UNION ALL SELECT 'commerce.paymentAmountMinor', coalesce(sum(amount_minor), 0)::text FROM commerce.payments
UNION ALL SELECT 'commerce.refundCount', count(*)::text FROM commerce.refunds
UNION ALL SELECT 'finance.journalEntryCount', count(*)::text FROM finance.journal_entries
UNION ALL SELECT 'finance.journalLineCount', count(*)::text FROM finance.journal_lines
UNION ALL SELECT 'finance.journalDebitMinor', coalesce(sum(debit_minor), 0)::text FROM finance.journal_lines
UNION ALL SELECT 'finance.journalCreditMinor', coalesce(sum(credit_minor), 0)::text FROM finance.journal_lines
UNION ALL SELECT 'finance.unbalancedJournalEntryCount', count(*)::text FROM (
    SELECT j.id
    FROM finance.journal_entries j
    LEFT JOIN finance.journal_lines l ON l.tenant_id=j.tenant_id AND l.journal_entry_id=j.id
    GROUP BY j.id
    HAVING coalesce(sum(l.debit_minor), 0)=0 OR coalesce(sum(l.debit_minor), 0)<>coalesce(sum(l.credit_minor), 0)
) unbalanced
UNION ALL SELECT 'finance.accountsReceivableLedgerMinor',
    coalesce(sum(l.debit_minor-l.credit_minor), 0)::text
    FROM finance.journal_lines l WHERE l.account_code='ACCOUNTS_RECEIVABLE'
UNION ALL SELECT 'finance.accountsReceivableSubledgerMinor',
    coalesce(sum(balance_minor), 0)::text FROM finance.customer_accounts
UNION ALL SELECT 'finance.inventoryLedgerMinor',
    coalesce(sum(l.debit_minor-l.credit_minor), 0)::text
    FROM finance.journal_lines l WHERE l.account_code='INVENTORY'
UNION ALL SELECT 'finance.inventorySubledgerMinor',
    coalesce(sum(inventory_value_minor), 0)::text FROM inventory.balances
UNION ALL SELECT 'finance.stockClearingLedgerMinor',
    (-coalesce(sum(l.debit_minor-l.credit_minor), 0))::text
    FROM finance.journal_lines l WHERE l.account_code='UNRECORDED_STOCK_CLEARING'
UNION ALL SELECT 'finance.stockClearingSubledgerMinor',
    coalesce(sum(s.provisional_cogs_minor-coalesce(r.released, 0)), 0)::text
    FROM inventory.sale_shortfalls s
    LEFT JOIN LATERAL (
        SELECT sum(x.provisional_cogs_released_minor) released
        FROM inventory.sale_shortfall_resolutions x
        WHERE x.tenant_id=s.tenant_id AND x.outlet_id=s.outlet_id AND x.shortfall_id=s.id
    ) r ON true
UNION ALL SELECT 'finance.accountsPayableLedgerMinor',
    (-coalesce(sum(l.debit_minor-l.credit_minor), 0))::text
    FROM finance.journal_lines l WHERE l.account_code='ACCOUNTS_PAYABLE'
UNION ALL SELECT 'finance.accountsPayableSubledgerMinor',
    coalesce(sum(amount_minor-paid_minor), 0)::text
    FROM finance.supplier_invoices WHERE status='OPEN'
UNION ALL SELECT 'customer.accountCount', count(*)::text FROM finance.customer_accounts
UNION ALL SELECT 'supplier.invoiceCount', count(*)::text FROM finance.supplier_invoices
UNION ALL SELECT 'hospitality.roomCount', count(*)::text FROM hospitality.rooms
UNION ALL SELECT 'hospitality.reservationCount', count(*)::text FROM hospitality.reservations
UNION ALL SELECT 'hospitality.stayCount', count(*)::text FROM hospitality.stays
UNION ALL SELECT 'hospitality.folioCount', count(*)::text FROM hospitality.folios
UNION ALL SELECT 'hospitality.folioEntryCount', count(*)::text FROM hospitality.folio_entries
UNION ALL SELECT 'configuration.tenantCapabilityCount', count(*)::text FROM core.tenant_capabilities
UNION ALL SELECT 'history.commandCount', count(*)::text FROM system.commands
UNION ALL SELECT 'history.auditEventCount', count(*)::text FROM system.audit_events
ORDER BY 1;
