export type GSTRow={id:string;direction:string;document_date:string;reference:string;party:{name?:string;gstin?:string};business_gstin:string|null;tax_mode:string;taxable_base:number;cgst:number;sgst:number;igst:number;total:number;items:Record<string,any>[]};
export function paise(v:unknown):number;
export function validGSTIN(v:unknown):boolean;
export function classify(r:GSTRow):string;
export function summarize(rows:GSTRow[]):{sales:number;purchases:number;output:number[];input:number[];warnings:number;hsn:{category:string;code:string;unit:string;rate:number;quantity:number;base:number;tax:number}[];classes:{category:string;count:number;base:number;tax:number}[]};
export function csv(rows:unknown[][]):string;
