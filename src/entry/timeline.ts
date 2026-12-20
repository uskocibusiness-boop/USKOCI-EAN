// USKOČI R53 canvas geometry as a pure frame model. Every function is a worklet so the
// UI thread evaluates each frame; React renders the static layer tree once.
export const INTRO_DURATION = 4030;
export const INTRO_ATLAS = {
  joined: [77,271,615,408], o:[1349,208,390,427], ci:[1757,91,339,548],
  k:[1042,211,324,420], s:[708,207,315,429], i:[2118,217,139,414],
  'green-head':[79,41,245,243], 'orange-head':[447,43,239,244],
  pin:[323,240,116,160], smile:[287,381,198,72], full:[0,0,2322,724],
} as const;
export type IntroName = keyof typeof INTRO_ATLAS;
/** Paint order of the original canvas. */
export const INTRO_ORDER: readonly IntroName[] = ['full','joined','green-head','orange-head','pin','smile','s','k','o','ci','i'];
/** Scale pivots of the original canvas, in logo space. */
export const INTRO_PIVOT: Partial<Record<IntroName,readonly [number,number]>> = { 'green-head':[202.5,161], pin:[383.5,321] };
/**
 * The original reveals `joined` by stamping circles of radius 116 along one cubic and its mirror (x' = 766 - x).
 * A round-capped stroke of width 232 whose dash grows with the same cubic arc length covers the same pixels
 * (Chromium comparison: at most 0.04% of visible pixels differ, t = 500..1100 ms).
 */
export const INTRO_JOINED_PATHS = ['M200 302C132 458 196 584 384 610','M566 302C634 458 570 584 382 610'] as const;
const ARC_STEPS = 64;
export const INTRO_JOINED_ARC: readonly number[] = (() => {
  const bez = (z:number,a:number,b:number,c:number,d:number) => {const u=1-z;return u*u*u*a+3*u*u*z*b+3*u*z*z*c+z*z*z*d;};
  const table=[0];let length=0,px=200,py=302;
  for(let i=1;i<=ARC_STEPS;i++){const z=i/ARC_STEPS,x=bez(z,200,132,196,384),y=bez(z,302,458,584,610);length+=Math.hypot(x-px,y-py);table.push(length);px=x;py=y;}
  return table;
})();
export const INTRO_JOINED_LENGTH = INTRO_JOINED_ARC[ARC_STEPS];
const clamp = (x:number) => { 'worklet'; return Math.max(0,Math.min(1,x)); };
const smooth = (x:number) => { 'worklet'; const c=clamp(x); return c*c*(3-2*c); };
const out = (x:number) => { 'worklet'; return 1-Math.pow(1-clamp(x),3); };
const mix = (a:number,b:number,t:number) => { 'worklet'; return a+(b-a)*t; };
const prog = (t:number,a:number,b:number) => { 'worklet'; return clamp((t-a)/(b-a)); };
export type IntroLayer = {tx:number; ty:number; sx:number; sy:number; opacity:number};
export type IntroRect = {left:number;top:number;width:number};
export type IntroFrameModel = {scale:number;x:number;y:number;joined:number;smile:number;layers:Record<IntroName,IntroLayer>;done:boolean};
/** Scale of the logo-mark phase; the layer tree is laid out at this scale so most frames draw 1:1. */
export function introMarkScale(W:number) { 'worklet'; return Math.min(250,W*.65)/597; }
/** Visible arc length of one joined stroke for reveal progress p (original circle parameter). */
export function introJoinedDash(p:number, arc:readonly number[]) {
  'worklet';
  const f=clamp(p)*ARC_STEPS,i=Math.min(ARC_STEPS-1,Math.floor(f));
  return arc[i]+(arc[i+1]-arc[i])*(f-i);
}
export function introFrame(time:number,W:number,H:number,end:IntroRect):IntroFrameModel {
  'worklet';
  const t = Math.max(0,Math.min(INTRO_DURATION,time));
  const sMark=introMarkScale(W),sFull=Math.min(W*.80,350)/2322,sEnd=end.width/2322;
  const centerY=H*.46,a=out(prog(t,2350,2950)),up=smooth(prog(t,3120,4020));
  const scale=mix(mix(sMark,sFull,a),sEnd,up),x=mix(mix(W/2-383.5*sMark,W/2-1161*sFull,a),end.left,up),y=mix(mix(centerY-360*sMark,centerY-360*sFull,a),end.top,up);
  const hidden={tx:0,ty:0,sx:1,sy:1,opacity:0};
  const layers:Record<IntroName,IntroLayer>={full:hidden,joined:hidden,'green-head':hidden,'orange-head':hidden,pin:hidden,smile:hidden,s:hidden,k:hidden,o:hidden,ci:hidden,i:hidden};
  const joined=smooth(prog(t,460,1150)),smile=smooth(prog(t,1450,1800));
  if(t>=3030) layers.full={tx:0,ty:0,sx:1,sy:1,opacity:1};
  else {
    if(joined>0)layers.joined={tx:0,ty:0,sx:1,sy:1,opacity:1};
    const approach=out(prog(t,50,460)),gap=(W/2+65)/sMark*(1-approach),blink=1-.75*(smooth(prog(t,1880,1970))*(1-smooth(prog(t,2020,2180))));
    const headAlpha=smooth(prog(t,35,250));
    layers['green-head']={tx:-gap,ty:0,sx:1,sy:blink,opacity:headAlpha};
    layers['orange-head']={tx:gap,ty:0,sx:1,sy:1,opacity:headAlpha};
    const pin=out(prog(t,1150,1450));
    if(pin>0)layers.pin={tx:0,ty:-40*(1-pin),sx:mix(.8,1,pin),sy:mix(.8,1,pin),opacity:1};
    if(smile>0)layers.smile={tx:0,ty:0,sx:1,sy:1,opacity:1};
    const letters=['s','k','o','ci','i'] as const;
    for(let i=0;i<letters.length;i++){const p=out(prog(t,2490+i*65,2730+i*65));if(p>0)layers[letters[i]]={tx:8*(1-p),ty:0,sx:1,sy:1,opacity:p};}
  }
  return {scale,x,y,joined,smile,layers,done:t>=INTRO_DURATION};
}
