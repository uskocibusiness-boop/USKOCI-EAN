// USKOČI R53 canvas geometry as a pure frame model. Every function is a worklet so the
// UI thread evaluates each frame; React renders the static layer tree once.
export const INTRO_DURATION = 4030;
// Keep a short fade for the authenticated or unmeasured route. On a measured
// welcome screen the permanent wordmark takes over in a single frame.
export const INTRO_COVER_END = INTRO_DURATION + 145;
const LAST_HANDOFF = 3660;
const REVEAL = {
  title: [30, 520], choices: [100, 420], actions: [170, 480],
} as const;
export type IntroPart = keyof typeof REVEAL;
export const INTRO_REVEAL_END = INTRO_DURATION + REVEAL.actions[0] + REVEAL.actions[1];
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
export function introCoverOpacity(time: number, welcome = false) {
  'worklet';
  if (welcome) return time < INTRO_DURATION ? 1 : 0;
  return 1 - smooth(prog(time, INTRO_DURATION, INTRO_COVER_END));
}
// The artwork and the reveal must use the same last safe retargeting time.
export function canAimIntro(time: number) {
  'worklet';
  return time <= LAST_HANDOFF;
}
export function introPhase(time: number, welcome: boolean) {
  'worklet';
  if (time >= (welcome ? INTRO_REVEAL_END : INTRO_COVER_END)) return 'done';
  return welcome && time >= INTRO_DURATION ? 'reveal' : 'covered';
}
export function introRevealStyle(time: number | null, part: IntroPart) {
  'worklet';
  const [delay, duration] = REVEAL[part];
  const start = INTRO_DURATION + delay;
  const opacity = time === null ? 1 : out(prog(time, start, start + duration));
  return { opacity, transform: [{ translateY: 12 * (1 - opacity) }] };
}
// The original squeeze held the green head flat from 1970 to 2020 ms.
// Ease directly through its minimum, keeping the same pivot and depth.
export function winkScale(time: number) {
  'worklet';
  const amount = time < 2000 ? smooth(prog(time,1880,2000)) : 1 - smooth(prog(time,2000,2180));
  return 1 - .75 * amount;
}
// Independent scalar clocks let Reanimated skip all unchanged mappers.
// During the wink only the head changes. Once the full logo is visible
// the eleven layers stay still while a single parent moves to the header.
export function artworkTime(time: number) {
  'worklet';
  if (time > 1800 && time < 2490) return 1800;
  if (time >= 3030) return 3030;
  if (time >= 2990) return 2990;
  return Math.max(0,time);
}
export function placementTime(time: number) {
  'worklet';
  if (time <= 2350) return 2350;
  if (time >= 2950 && time <= 3120) return 2950;
  return Math.min(4020,time);
}
export type IntroLayer = {tx:number; ty:number; sx:number; sy:number; opacity:number};
export type IntroRect = {left:number;top:number;width:number;fallback?:true};
export type IntroArrival = {end:IntroRect; from?:{time:number;x:number;y:number;scale:number}};
export type IntroArtwork = {joined:number;smile:number;layers:Record<IntroName,IntroLayer>};
export type IntroFrameModel = IntroArtwork & {scale:number;x:number;y:number;done:boolean};
/** Scale of the logo-mark phase; the layer tree is laid out at this scale so most frames draw 1:1. */
export function introMarkScale(W:number) { 'worklet'; return Math.min(250,W*.65)/597; }
/** Visible arc length of one joined stroke for reveal progress p (original circle parameter). */
export function introJoinedDash(p:number, arc:readonly number[]) {
  'worklet';
  const f=clamp(p)*ARC_STEPS,i=Math.min(ARC_STEPS-1,Math.floor(f));
  return arc[i]+(arc[i+1]-arc[i])*(f-i);
}
export function introPlacement(t:number,W:number,H:number,end:IntroRect) {
  'worklet';
  const sMark=introMarkScale(W),sFull=Math.min(W*.80,350)/2322,sEnd=end.width/2322;
  const centerY=H*.46,a=out(prog(t,2350,2950)),up=smooth(prog(t,3120,4020));
  const scale=mix(mix(sMark,sFull,a),sEnd,up),x=mix(mix(W/2-383.5*sMark,W/2-1161*sFull,a),end.left,up),y=mix(mix(centerY-360*sMark,centerY-360*sFull,a),end.top,up);
  return {scale,x,y};
}
// The authenticated header may mount after the account read, while the
// wordmark is already moving. Start a late handoff from the displayed
// frame, never from where the new destination would have put it.
export function introArrival(t:number,W:number,H:number,arrival:IntroArrival) {
  'worklet';
  const {from,end}=arrival;
  const opacity=end.fallback ? 1-smooth(prog(t,LAST_HANDOFF,4020)) : 1;
  if (!from) return {...introPlacement(t,W,H,end),opacity};
  const p=smooth(prog(t,from.time,4020));
  return {x:mix(from.x,end.left,p),y:mix(from.y,end.top,p),scale:mix(from.scale,end.width/2322,p),opacity};
}
export function aimIntro(t:number,W:number,H:number,current:IntroArrival,end:IntroRect):IntroArrival {
  'worklet';
  const old=current.end;
  // A very late measurement leaves less than 360ms to cross the screen.
  // Fade the unmeasured mark in place instead of blinking to the header.
  if (!canAimIntro(t) || (old.left===end.left && old.top===end.top && old.width===end.width && old.fallback===end.fallback)) return current;
  if (t<=3120) return {end};
  const {x,y,scale}=introArrival(t,W,H,current);
  return {end,from:{time:t,x,y,scale}};
}
export function introArtwork(t:number,W:number):IntroArtwork {
  'worklet';
  const sMark=introMarkScale(W);
  const hidden={tx:0,ty:0,sx:1,sy:1,opacity:0};
  const layers:Record<IntroName,IntroLayer>={full:hidden,joined:hidden,'green-head':hidden,'orange-head':hidden,pin:hidden,smile:hidden,s:hidden,k:hidden,o:hidden,ci:hidden,i:hidden};
  const joined=smooth(prog(t,460,1150)),smile=smooth(prog(t,1450,1800));
  if(t>=3030) layers.full={tx:0,ty:0,sx:1,sy:1,opacity:1};
  else {
    if(joined>0)layers.joined={tx:0,ty:0,sx:1,sy:1,opacity:1};
    const approach=out(prog(t,50,460)),gap=(W/2+65)/sMark*(1-approach),blink=winkScale(t);
    const headAlpha=smooth(prog(t,35,250));
    layers['green-head']={tx:-gap,ty:0,sx:1,sy:blink,opacity:headAlpha};
    layers['orange-head']={tx:gap,ty:0,sx:1,sy:1,opacity:headAlpha};
    const pin=out(prog(t,1150,1450));
    if(pin>0)layers.pin={tx:0,ty:-40*(1-pin),sx:mix(.8,1,pin),sy:mix(.8,1,pin),opacity:1};
    if(smile>0)layers.smile={tx:0,ty:0,sx:1,sy:1,opacity:1};
    const letters=['s','k','o','ci','i'] as const;
    for(let i=0;i<letters.length;i++){const p=out(prog(t,2490+i*65,2730+i*65));if(p>0)layers[letters[i]]={tx:8*(1-p),ty:0,sx:1,sy:1,opacity:p};}
  }
  return {joined,smile,layers};
}
export function introFrame(time:number,W:number,H:number,end:IntroRect):IntroFrameModel {
  'worklet';
  const t = Math.max(0,Math.min(INTRO_DURATION,time));
  return {...introPlacement(t,W,H,end),...introArtwork(t,W),done:t>=INTRO_DURATION};
}
