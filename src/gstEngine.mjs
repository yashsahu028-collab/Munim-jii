export const paise=v=>Math.round(Number(v||0)*100);
export const validGSTIN=v=>/^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/.test(v||'');
export function classify(r){
 if(r.tax_mode==='none')return 'Non-GST mode (review)';
 const gst=r.party?.gstin||'';
 if(gst&&!validGSTIN(gst))return 'Review GSTIN';
 if(gst)return 'B2B';
 if(r.tax_mode==='inter'&&paise(r.total)>(r.document_date<'2024-08-01'?25000000:10000000))return 'B2CL candidate';
 return 'B2CS candidate';
}
export function summarize(rows){
 const totals={sales:0,purchases:0,output:[0,0,0],input:[0,0,0],warnings:0};const hsn=new Map();const classes=new Map();
 for(const r of rows){const sale=r.direction==='sale';const taxes=['cgst','sgst','igst'].map(k=>paise(r[k]));const bucket=sale?totals.output:totals.input;taxes.forEach((v,i)=>bucket[i]+=v);totals[sale?'sales':'purchases']+=paise(r.taxable_base);
 const category=sale?classify(r):'Purchase';const c=classes.get(category)||{category,count:0,base:0,tax:0};c.count++;c.base+=paise(r.taxable_base);c.tax+=taxes.reduce((a,b)=>a+b,0);classes.set(category,c);
 if(r.tax_mode!=='none'&&(!validGSTIN(sale?r.business_gstin:r.party?.gstin)||category==='Review GSTIN'||r.tax_mode==='inter'))totals.warnings++;
 if(!sale)continue;
 for(const line of r.items||[]){const code=String(line.hsn||'').trim()||'Missing';const unit=line.unit||'Unknown';const rate=Number(line.gst_rate||0);const key=JSON.stringify([category,code,unit,rate]);const h=hsn.get(key)||{category,code,unit,rate,quantity:0,base:0,tax:0};h.quantity+=Number(line.quantity);h.base+=paise(line.total)-paise(line.tax);h.tax+=paise(line.tax);hsn.set(key,h);if(!/^\d{4}(\d{2})?(\d{2})?$/.test(code))totals.warnings++;}
 }
 return {...totals,hsn:[...hsn.values()],classes:[...classes.values()]};
}
export function csv(rows){return rows.map(row=>row.map(v=>{let s=String(v??'');if(/^[\s]*[=+\-@\t\r]/.test(s)&&typeof v!=='number')s="'"+s;return '"'+s.replaceAll('"','""')+'"';}).join(',')).join('\r\n');}
