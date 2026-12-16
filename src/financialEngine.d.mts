export type Movement={id:string;product_id:string;quantity:number;note:string;created_at:string};
export function costInventory(movements:Movement[],purchases:any[],sales:any[],verified:any[]):{balances:Map<string,{quantity:number;value:number}>;missing:Movement[];entries:{movement:Movement;cost:number;kind:string}[]};
