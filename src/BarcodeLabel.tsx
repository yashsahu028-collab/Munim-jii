import {useMemo} from 'react';
import QRCode from './vendor/qr/index.mjs';
export function BarcodeLabel({code}:{code:string}){
 const path=useMemo(()=>{if(!/^[\x20-\x7e]{1,80}$/.test(code))return null;const qr=new QRCode(-1,1);qr.addData(code);qr.make();const n=qr.getModuleCount();let d='';for(let y=0;y<n;y++)for(let x=0;x<n;x++)if(qr.isDark(y,x))d+=`M${x+4} ${y+4}h1v1h-1z`;return {d,n:n+8}},[code]);
 if(!path)return <p>Enter 1–80 printable ASCII characters to preview a QR code.</p>;
 return <svg xmlns="http://www.w3.org/2000/svg" viewBox={`0 0 ${path.n} ${path.n}`} width="220" height="220" role="img" aria-label={`QR product code ${code}`} shapeRendering="crispEdges"><rect width={path.n} height={path.n} fill="white"/><path d={path.d} fill="black"/></svg>
}
