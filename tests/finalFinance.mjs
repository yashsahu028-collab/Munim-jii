import assert from 'node:assert/strict';import {summarize} from '../src/finalFinance.mjs';
const day='2026-12-16';const j=[];const add=(source,account,amount,flow='')=>j.push({source,account,amount,flow,day});
add('opening','Cash',10000);add('opening','Inventory',3200);add('opening','Capital',-13200);
add('purchase','Inventory',4000);add('purchase','Accounts payable',-4000);
add('sale','Accounts receivable',1000);add('sale','Sales revenue',-1000);add('stock','COGS',720);add('stock','Inventory',-720);
add('receipt','Cash',1000,'Operating');add('receipt','Accounts receivable',-1000);add('manual','Fixed assets',500,'Investing');add('manual','Cash',-500,'Investing');add('manual','Bank',200,'Transfer');add('manual','Cash',-200,'Transfer');
const r=summarize(j,day,day);const rows=Object.fromEntries(r.rows);assert.equal(r.inventory,648000);assert.equal(r.difference,0);assert.equal(r.cashDifference,0);assert.equal(rows['Gross profit'],28000);assert.equal(rows['Operating cash flow'],100000);assert.equal(rows['Investing cash flow'],-50000);assert.equal(rows['Opening cash and bank'],1000000);console.log('7 financial statement assertions passed');
