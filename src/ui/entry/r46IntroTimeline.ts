// Original R46 canvas geometry; pure frame model, independent of Auth and rendering.
export const R46_DURATION = 4030;
export const R46_ATLAS = {
  joined: [77,271,615,408], o:[1349,208,390,427], ci:[1757,91,339,548],
  k:[1042,211,324,420], s:[708,207,315,429], i:[2118,217,139,414],
  'green-head':[79,41,245,243], 'orange-head':[447,43,239,244],
  pin:[323,240,116,160], smile:[287,381,198,72], full:[0,0,2322,724],
} as const;
const clamp = (x:number) => Math.max(0,Math.min(1,x));
const smooth = (x:number) => { x=clamp(x); return x*x*(3-2*x); };
const out = (x:number) => 1-Math.pow(1-clamp(x),3);
const mix = (a:number,b:number,t:number) => a+(b-a)*t;
const prog = (t:number,a:number,b:number) => clamp((t-a)/(b-a));
const bez = (z:number,a:number,b:number,c:number,d:number) => {const u=1-z;return u*u*u*a+3*u*u*z*b+3*u*z*z*c+z*z*z*d;};
type Name = keyof typeof R46_ATLAS;
type Layer = {name:Name; tx:number; ty:number; sx:number; sy:number; cx:number; cy:number; opacity:number};
export type R46Rect = {left:number;top:number;width:number};
export function r46Frame(time:number,W:number,H:number,end:R46Rect) {
  const t = Math.max(0,Math.min(R46_DURATION,time));
  const sMark=Math.min(250,W*.65)/597,sFull=Math.min(W*.80,350)/2322,sEnd=end.width/2322;
  const centerY=H*.46,a=out(prog(t,2350,2950)),up=smooth(prog(t,3120,4020));
  const scale=mix(mix(sMark,sFull,a),sEnd,up),x=mix(mix(W/2-383.5*sMark,W/2-1161*sFull,a),end.left,up),y=mix(mix(centerY-360*sMark,centerY-360*sFull,a),end.top,up);
  const layers:Layer[]=[];
  const add=(name:Name,tx=0,ty=0,sx=1,sy=1,cx=0,cy=0,opacity=1)=>{if(opacity>0)layers.push({name,tx,ty,sx,sy,cx,cy,opacity});};
  const joined=smooth(prog(t,460,1150)),smile=smooth(prog(t,1450,1800));
  const circles:{x:number;y:number;r:number}[]=[];
  if(t>=3030) add('full');
  else {
    if(joined>0){add('joined');if(joined<1){const n=Math.max(1,Math.ceil(joined*120));for(let i=0;i<=n;i++){const q=joined*i/n,r=116*Math.min(1,.80+q*4,joined*12),cx=bez(q,200,132,196,384),cy=bez(q,302,458,584,610);circles.push({x:cx,y:cy,r},{x:766-cx,y:cy,r});}}}
    const approach=out(prog(t,50,460)),gap=(W/2+65)/sMark*(1-approach),blink=1-.75*(smooth(prog(t,1880,1970))*(1-smooth(prog(t,2020,2180))));
    const headAlpha=smooth(prog(t,35,250));add('green-head',-gap,0,1,blink,202.5,161,headAlpha);add('orange-head',gap,0,1,1,0,0,headAlpha);
    const pin=out(prog(t,1150,1450));if(pin>0)add('pin',0,-40*(1-pin),mix(.8,1,pin),mix(.8,1,pin),383.5,321);
    if(smile>0)add('smile');
    (['s','k','o','ci','i'] as const).forEach((name,i)=>{const p=out(prog(t,2490+i*65,2730+i*65));add(name,8*(1-p),0,1,1,0,0,p);});
  }
  return {scale,x,y,layers,joined,smile,circles,done:t>=R46_DURATION};
}
