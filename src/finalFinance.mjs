export function summarize(journal,from,to){
 const cents=x=>Math.round(Number(x.amount)*100);
 const sum=(accounts,filter)=>journal.filter(x=>accounts.includes(x.account)&&filter(x)).reduce((s,x)=>s+cents(x),0);
 const period=x=>x.source!=='opening'&&x.day>=from&&x.day<=to;
 const end=x=>x.day<=to;
 const p=(...a)=>sum(a,period),e=(...a)=>sum(a,end);
 const sales=-p('Sales revenue'),other=-p('Other income'),cogs=p('COGS'),expenses=p('Operating expenses','Stock loss');
 const inventory=e('Inventory'),assets=e('Cash','Bank','Fixed assets','Inventory','Accounts receivable','Input GST'),liabilities=-e('Loans payable','Accounts payable','Output GST'),equity=-e('Capital','Sales revenue','Other income','COGS','Operating expenses','Stock loss');
 const cash=e('Cash','Bank'),opening=sum(['Cash','Bank'],x=>x.day<from||(x.source==='opening'&&x.day===from));
 const flow=f=>sum(['Cash','Bank'],x=>period(x)&&x.flow===f),op=flow('Operating'),inv=flow('Investing'),fin=flow('Financing');
 const difference=assets-liabilities-equity,cashDifference=cash-opening-op-inv-fin;
 return {inventory,difference,cashDifference,rows:[['Sales revenue',sales],['Cost of goods sold',cogs],['Gross profit',sales-cogs],['Other income',other],['Operating expenses and stock loss',expenses],['Net profit',sales-cogs+other-expenses],['Inventory',inventory],['Total assets',assets],['Total liabilities',liabilities],['Equity including retained earnings',equity],['Balance sheet difference',difference],['Opening cash and bank',opening],['Operating cash flow',op],['Investing cash flow',inv],['Financing cash flow',fin],['Closing cash and bank',cash],['Cash reconciliation difference',cashDifference]]};
}
