import { createHash, randomUUID } from 'node:crypto';
import { Pool } from 'pg';
import { expect, test, type Page } from '@playwright/test';
import { hashPassword, stableStringify } from '../../apps/api/src/security';

test.use({extraHTTPHeaders:{'x-forwarded-for':'198.51.100.64'}});
const pool=new Pool({connectionString:process.env.MAZAO_E2E_DATABASE_URL});
test.afterAll(async()=>{await pool.end();});
async function signIn(page:Page,email:string,password:string,name:string){await page.goto('/');await page.getByLabel('Email',{exact:true}).fill(email);await page.getByLabel('Password',{exact:true}).fill(password);await page.getByRole('button',{name:'Sign in',exact:true}).click();await expect(page.getByLabel('Signed in as '+name)).toBeVisible();}
async function signOut(page:Page) {
  await page.getByRole('button', { name: 'Sign out', exact: true }).click();
  await expect(page.getByLabel('Email', { exact: true })).toBeVisible();
}
async function service(page:Page,heading:string,name:string){await expect(page.getByLabel('Signed in as '+name)).toBeVisible();const nav=page.getByRole('button',{name:/Tables & kitchen/});if(!await nav.first().isVisible())await page.getByRole('button',{name:'More',exact:true}).click();await nav.last().click();await expect(page.getByRole('heading',{name:heading,exact:true})).toBeVisible();}

test('real waiter persists table lines and exact-once kitchen bar tickets while cook reads only assigned station and trading evidence stays unchanged',async({page},testInfo)=>{
  test.setTimeout(180_000);
  const tenantId=randomUUID(),outletId=randomUUID(),password='Disposable-orders-'+randomUUID(),passwordHash=await hashPassword(password);
  const actors=Object.fromEntries(['admin','waiter','cook'].map(role=>[role,{id:randomUUID(),deviceId:randomUUID(),email:`orders-${role}-${randomUUID()}@example.invalid`,name:'Orders Browser '+role}]));
  await pool.query("INSERT INTO core.tenants(id,name,currency,time_zone) VALUES($1,'Disposable orders browser','KES','Africa/Nairobi')",[tenantId]);await pool.query("INSERT INTO core.outlets(id,tenant_id,name,time_zone) VALUES($1,$2,'Orders browser outlet','Africa/Nairobi')",[outletId,tenantId]);await pool.query("INSERT INTO core.tenant_capabilities(tenant_id,capability) VALUES($1,'restaurant'),($1,'commerce'),($1,'inventory')",[tenantId]);
  for(const [role,actor] of Object.entries(actors)){await pool.query('INSERT INTO identity.users(id,email,password_hash,full_name) VALUES($1,$2,$3,$4)',[actor.id,actor.email,passwordHash,actor.name]);await pool.query('INSERT INTO identity.memberships(tenant_id,user_id,role) VALUES($1,$2,$3)',[tenantId,actor.id,role]);await pool.query('INSERT INTO identity.devices(id,tenant_id,outlet_id,assigned_user_id,label) VALUES($1,$2,$3,$4,$5)',[actor.deviceId,tenantId,outletId,actor.id,role+' logical workspace']);}
  await page.setViewportSize({width:1024,height:600});await signIn(page,actors.admin.email,password,actors.admin.name);
  const fixture=await page.evaluate(async({cookDevice})=>{
    const session=await(await fetch('/api/v1/auth/me')).json();
    const command=async(type:string,payload:Record<string,unknown>,expectedVersions:Record<string,number>={})=>{const response=await fetch('/api/v1/commands',{method:'POST',headers:{'content-type':'application/json','x-csrf-token':session.csrfToken},body:JSON.stringify({protocolVersion:1,commandId:crypto.randomUUID(),tenantId:session.tenant.id,deviceId:session.deviceId,type,occurredAt:new Date().toISOString(),expectedVersions,payload})});const result=await response.json();if(!response.ok||result.status!=='CONFIRMED')throw new Error('Disposable orders fixture failed: '+JSON.stringify(result));return result.value;};
    const area=await command('restaurant.section.save',{name:'Garden',active:true}),table=await command('restaurant.table.save',{name:'Garden 4',sectionId:area.sectionId,seats:4,active:true});
    const kitchen=await command('restaurant.station.save',{name:'Hot kitchen',kind:'KITCHEN',charactersPerLine:42,active:true}),bar=await command('restaurant.station.save',{name:'Service bar',kind:'BAR',charactersPerLine:42,active:true});
    const meal=await command('catalog.product.create',{name:'Prepared lunch plate',sku:'ORDER-MEAL',baseUnit:'plate',itemKind:'PREPARED',currency:'KES',sellingPriceMinor:12000,costPriceMinor:0,taxRateBps:1600});
    const drink=await command('catalog.product.create',{name:'Bottled juice',sku:'ORDER-DRINK',baseUnit:'each',itemKind:'STOCKED_GOOD',currency:'KES',sellingPriceMinor:3000,costPriceMinor:1000,taxRateBps:1600});
    await command('restaurant.menu.save',{productId:meal.productId,stationIds:[kitchen.stationId],preparationLabel:'Lunch plate',instructions:'Standard plated meal',available:true},{['product:'+meal.productId]:1});await command('restaurant.menu.save',{productId:drink.productId,stationIds:[bar.stationId],preparationLabel:'Bottled juice',instructions:'Serve chilled',available:true},{['product:'+drink.productId]:1});await command('restaurant.station.assign',{deviceId:cookDevice,stationIds:[kitchen.stationId]},{['device:'+cookDevice]:1});
    await command('inventory.receive',{documentReference:'DISPOSABLE-ORDERS-DELIVERY',lines:[{productId:drink.productId,quantity:'5',unitCostMinor:1000}]});const shift=await command('shift.open',{openingFloatMinor:10000});const sale=await command('sales.order.settle',{shiftId:shift.shiftId,lines:[{productId:drink.productId,quantity:'1'}],tenders:[{method:'CASH',amountMinor:5000,currency:'KES'}]},{['shift:'+shift.shiftId]:shift.version,['product:'+drink.productId]:1});
    return {tableId:table.tableId as string,kitchenId:kitchen.stationId as string,barId:bar.stationId as string,mealId:meal.productId as string,drinkId:drink.productId as string,saleId:sale.saleId as string,receipt:await(await fetch('/api/v1/sales/orders/'+sale.saleId+'/receipt')).json()};
  },{cookDevice:actors.cook.deviceId});
  const tradingEvidence=async()=>Promise.all(['catalog.products','inventory.balances','inventory.movements','commerce.orders','commerce.order_lines','commerce.payments','commerce.shifts','finance.journal_entries','finance.journal_lines'].map(async table=>(await pool.query(`SELECT to_jsonb(x)::text evidence FROM ${table} x WHERE tenant_id=$1 ORDER BY to_jsonb(x)::text`,[tenantId])).rows));const before=await tradingEvidence();
  await signOut(page);await signIn(page,actors.waiter.email,password,actors.waiter.name);await service(page,'Restaurant orders',actors.waiter.name);
  await expect(page.getByRole('button',{name:'Sell',exact:true})).toHaveCount(0);await page.getByRole('button',{name:'Start order at Garden 4',exact:true}).click();let dialog=page.getByRole('dialog',{name:'Start table order',exact:true});await dialog.getByLabel('Tab label',{exact:true}).fill('Garden guests');await dialog.getByRole('button',{name:'Create order',exact:true}).click();await expect(dialog).toHaveCount(0);
  const sourceOrder=(await pool.query('SELECT id,version::text FROM restaurant.orders WHERE tenant_id=$1',[tenantId])).rows[0];expect(sourceOrder.version).toBe('1');
  await page.getByRole('button',{name:'Add menu item Prepared lunch plate',exact:true}).click();await page.getByRole('button',{name:'Add menu item Bottled juice',exact:true}).click();await page.getByRole('article',{name:'Draft line 1 Prepared lunch plate',exact:true}).getByLabel('Quantity',{exact:true}).fill('2');await page.getByRole('article',{name:'Draft line 1 Prepared lunch plate',exact:true}).getByLabel('Item preparation notes',{exact:true}).fill('Sauce on the side');await page.getByRole('article',{name:'Draft line 1 Prepared lunch plate',exact:true}).getByLabel('Preparation choices (one per line, up to eight)',{exact:true}).fill('No chilli');await page.getByLabel('Order notes',{exact:true}).fill('Serve together');await page.getByRole('button',{name:'Save order draft',exact:true}).click();await expect(page.getByRole('button',{name:'Fire order',exact:true})).toBeEnabled();
  await page.getByRole('button',{name:'Hold order',exact:true}).click();dialog=page.getByRole('dialog',{name:'Hold order',exact:true});await dialog.getByLabel('Reason',{exact:true}).fill('Guests waiting for everyone');await dialog.getByRole('button',{name:'Hold order',exact:true}).click();await expect(dialog).toHaveCount(0);await page.getByRole('button',{name:'Resume order',exact:true}).click();dialog=page.getByRole('dialog',{name:'Resume order',exact:true});await dialog.getByLabel('Reason',{exact:true}).fill('All guests seated');await dialog.getByRole('button',{name:'Resume order',exact:true}).click();await expect(dialog).toHaveCount(0);
  const sourceLines=(await pool.query('SELECT id,product_id,quantity::text,unit_price_minor::text,tax_rate_bps,product_version::text,menu_version::text FROM restaurant.order_lines WHERE tenant_id=$1 AND order_id=$2 ORDER BY id',[tenantId,sourceOrder.id])).rows;expect(sourceLines).toHaveLength(2);expect(sourceLines.find(row=>row.product_id===fixture.mealId)).toMatchObject({quantity:'2.000000',unit_price_minor:'12000',tax_rate_bps:1600});
  let lost=false;await page.route('**/api/v1/commands',async route=>{const command=route.request().postDataJSON();if(command.type==='restaurant.order.fire'&&!lost){lost=true;const response=await route.fetch();expect(response.status()).toBe(200);expect((await response.json()).status).toBe('CONFIRMED');await route.abort('failed');return;}await route.continue();});
  await page.getByRole('button',{name:'Fire order',exact:true}).click();dialog=page.getByRole('dialog',{name:'Create station tickets',exact:true});await dialog.getByRole('button',{name:'Create station tickets',exact:true}).click();await expect(dialog.getByRole('button',{name:'Check order action status',exact:true})).toBeEnabled();await page.reload();await service(page,'Restaurant orders',actors.waiter.name);await page.getByRole('button',{name:'Check order action status',exact:true}).click();await expect(page.getByRole('heading',{name:'Fired lines · read only',exact:true})).toBeVisible();
  const originalTickets=(await pool.query('SELECT id,batch_id,station_id,document_hash,snapshot FROM restaurant.tickets WHERE tenant_id=$1 ORDER BY id',[tenantId])).rows;expect(originalTickets).toHaveLength(2);for(const row of originalTickets){expect(row.document_hash).toBe(createHash('sha256').update(stableStringify(row.snapshot)).digest('hex'));expect(row.snapshot.type).toBe('NEW');expect(row.snapshot.waiter.id).toBe(actors.waiter.id);expect(row.snapshot.lines.every((line:{lineId:string})=>sourceLines.some(source=>source.id===line.lineId))).toBe(true);}
  expect((await pool.query('SELECT count(*)::int total FROM restaurant.fire_batches WHERE tenant_id=$1',[tenantId])).rows[0].total).toBe(1);await expect(page.getByRole('button',{name:/^(Print|Take payment|Mark ready|Serve order|Charge room)/})).toHaveCount(0);

  await signOut(page);await signIn(page,actors.cook.email,password,actors.cook.name);await service(page,'Station tickets',actors.cook.name);await expect(page.getByRole('button',{name:'Hot kitchen',exact:true})).toBeVisible();await expect(page.getByRole('button',{name:'Service bar',exact:true})).toHaveCount(0);await expect(page.getByRole('button',{name:'Orders',exact:true})).toHaveCount(0);await expect(page.getByText('2 × Lunch plate',{exact:true})).toBeVisible();await expect(page.getByText('Sauce on the side',{exact:true})).toBeVisible();const foreignFeed=await page.evaluate(async stationId=>(await fetch('/api/v1/restaurant/stations/'+stationId+'/tickets')).status,fixture.barId);expect(foreignFeed).toBe(403);
  for (const [action, status] of [['Acknowledge ticket', 'ACKNOWLEDGED'], ['Start preparation', 'PREPARING'], ['Mark ready', 'READY']]) {
    await page.getByRole('button', { name: action, exact: true }).click();
    await expect(page.getByText(status, { exact: true })).toBeVisible();
  }
  await testInfo.attach('restaurant-real-cook-1024x600.png',{body:await page.screenshot({fullPage:false}),contentType:'image/png'});
  await signOut(page);await signIn(page,actors.waiter.email,password,actors.waiter.name);await service(page,'Restaurant orders',actors.waiter.name);await page.getByRole('button',{name:'Open order Garden guests',exact:true}).click();await page.getByRole('button',{name:'Add menu item Prepared lunch plate',exact:true}).click();await page.getByRole('article',{name:'Draft line 1 Prepared lunch plate',exact:true}).getByLabel('Item preparation notes',{exact:true}).fill('Supplemental guest');await page.getByRole('button',{name:'Save order draft',exact:true}).click();await expect(page.getByRole('button',{name:'Fire order',exact:true})).toBeEnabled();await page.getByRole('button',{name:'Fire order',exact:true}).click();dialog=page.getByRole('dialog',{name:'Create station tickets',exact:true});await dialog.getByRole('button',{name:'Create station tickets',exact:true}).click();await expect(dialog).toHaveCount(0);
  const batches=(await pool.query('SELECT id,fire_revision,ticket_type,original_batch_id FROM restaurant.fire_batches WHERE tenant_id=$1 ORDER BY fire_revision',[tenantId])).rows;expect(batches.map(row=>row.ticket_type)).toEqual(['NEW','ADD_ON']);expect(batches[1].original_batch_id).toBe(batches[0].id);const finalTickets=(await pool.query('SELECT id,batch_id,station_id,document_hash,snapshot FROM restaurant.tickets WHERE tenant_id=$1 ORDER BY id',[tenantId])).rows;expect(finalTickets).toHaveLength(3);for(const original of originalTickets)expect(finalTickets.find(row=>row.id===original.id)).toEqual(original);expect(finalTickets.find(row=>row.batch_id===batches[1].id).snapshot.lines).toHaveLength(1);expect((await pool.query('SELECT count(*)::int total FROM restaurant.ticket_lines WHERE tenant_id=$1',[tenantId])).rows[0].total).toBe(3);expect(await tradingEvidence()).toEqual(before);
  const kitchenTicket = page.getByRole('article').filter({ has: page.getByRole('heading', { name: 'Hot kitchen', exact: true }) })
    .filter({ has: page.getByText('READY', { exact: true }) });
  await kitchenTicket.getByRole('button', { name: 'Confirm served to guest', exact: true }).click();
  dialog = page.getByRole('dialog', { name: 'Confirm served handoff', exact: true });
  await dialog.getByRole('button', { name: 'Confirm guest handoff', exact: true }).click();
  await expect(dialog).toHaveCount(0);
  await expect(page.getByText('SERVED', { exact: true })).toBeVisible();

  const barTicket = page.getByRole('article').filter({ has: page.getByRole('heading', { name: 'Service bar', exact: true }) });
  await barTicket.getByRole('button', { name: 'Request ticket void', exact: true }).click();
  dialog = page.getByRole('dialog', { name: 'Request ticket void', exact: true });
  await dialog.getByLabel('Reason for the request', { exact: true }).fill('Guest cancelled before preparation');
  await dialog.getByRole('button', { name: 'Record void request', exact: true }).click();
  await expect(dialog).toHaveCount(0);
  await expect(barTicket.getByText('VOID REQUESTED', { exact: true })).toBeVisible();

  const originalReceipt=await page.evaluate(async saleId=>(await fetch('/api/v1/sales/orders/'+saleId+'/receipt')).status,fixture.saleId);expect(originalReceipt).toBe(403);
  await signOut(page);
  await signIn(page, actors.admin.email, password, actors.admin.name);
  await service(page, 'Restaurant orders', actors.admin.name);
  await page.getByRole('button', { name: 'Open order Garden guests', exact: true }).click();
  await barTicket.getByRole('button', { name: 'Approve ticket void', exact: true }).click();
  dialog = page.getByRole('dialog', { name: 'Approve ticket void', exact: true });
  await expect(dialog).toContainText('Guest cancelled before preparation');
  await dialog.getByLabel('Manager approval note', { exact: true }).fill('Approved after checking with bar');
  await dialog.getByRole('button', { name: 'Approve void request', exact: true }).click();
  await expect(dialog).toHaveCount(0);
  await expect(barTicket.getByText('VOIDED', { exact: true })).toBeVisible();
  await expect(barTicket).toContainText('Guest cancelled before preparation');
  await expect(barTicket).toContainText('Approved after checking with bar');
  const events = (await pool.query("SELECT status,event_reason FROM restaurant.ticket_state_events WHERE tenant_id=$1 AND status IN ('SERVED','VOID_REQUESTED','VOIDED') ORDER BY created_at", [tenantId])).rows;
  expect(events).toEqual([
    { status: 'SERVED', event_reason: '' },
    { status: 'VOID_REQUESTED', event_reason: 'Guest cancelled before preparation' },
    { status: 'VOIDED', event_reason: 'Approved after checking with bar' },
  ]);
  expect(await tradingEvidence()).toEqual(before);
  const currentReceipt = await page.evaluate(async saleId => (await fetch('/api/v1/sales/orders/' + saleId + '/receipt')).json(), fixture.saleId);
  expect(currentReceipt).toEqual(fixture.receipt);
  await page.setViewportSize({width:390,height:844});expect(await page.evaluate(()=>document.documentElement.scrollWidth)).toBeLessThanOrEqual(390);await testInfo.attach('restaurant-real-order-390x844.png',{body:await page.screenshot({fullPage:false}),contentType:'image/png'});
});
