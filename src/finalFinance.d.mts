export type JournalLine={source:string;day:string;account:string;amount:number|string;flow:string};
export function summarize(journal:JournalLine[],from:string,to:string):{inventory:number;difference:number;cashDifference:number;rows:[string,number][]};
