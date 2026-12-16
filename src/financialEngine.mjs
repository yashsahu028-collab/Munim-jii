export function costInventory(movements,purchases,sales,verified){
 const balances=new Map(), missing=[], entries=[];
 const costs=new Map(verified.map(x=>[x.movement_id,Number(x.unit_cost)]));
 const buys=new Map(purchases.map(x=>[x.id,x])), sells=new Map(sales.map(x=>[x.id,x]));
 const sorted=[...movements].sort((a,b)=>a.created_at.localeCompare(b.created_at)||a.id.localeCompare(b.id));
 for(const m of sorted){
  const b=balances.get(m.product_id)||{quantity:0,value:0}; const q=Number(m.quantity); let cost=0;
  const purchase=m.note.startsWith('Purchase ')?buys.get(m.note.slice(9)):undefined;
  const sale=m.note.startsWith('Invoice ')?sells.get(m.note.slice(8)):undefined;
  if(q>0){const lines=purchase?.items.filter(x=>x.product_id===m.product_id)||[];
   if(lines.length===1&&Number(lines[0].quantity)===q)cost=Math.round(q*Number(lines[0].cost)*100);
   else if(!m.note.startsWith('Purchase ')&&costs.has(m.id))cost=Math.round(q*costs.get(m.id)*100);
   else {missing.push(m);continue;}
   b.quantity+=q;b.value+=cost;
  }else{if(b.quantity+q < -0.000001||b.quantity<=0){missing.push(m);continue;}cost=Math.round(b.value*(-q)/b.quantity);b.quantity+=q;b.value-=cost;}
  balances.set(m.product_id,b);entries.push({movement:m,cost,kind:q>0?(purchase?'purchase':'opening'):(sale?'sale':'adjustment')});
 }
 return {balances,missing,entries};
}
