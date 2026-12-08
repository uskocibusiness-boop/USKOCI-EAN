import Svg, { ClipPath, Defs, G, Image, Path, Rect } from 'react-native-svg';
import { useId } from 'react';
import { R46_ATLAS, r46Frame, type R46Rect } from './r46IntroTimeline';
const art = {
  joined: require('../../../assets/brand/r46/intro/joined.webp'),
  o: require('../../../assets/brand/r46/intro/o.webp'), ci: require('../../../assets/brand/r46/intro/ci.webp'),
  k: require('../../../assets/brand/r46/intro/k.webp'), s: require('../../../assets/brand/r46/intro/s.webp'),
  i: require('../../../assets/brand/r46/intro/i.webp'), 'green-head': require('../../../assets/brand/r46/intro/green-head.webp'),
  'orange-head': require('../../../assets/brand/r46/intro/orange-head.webp'), pin: require('../../../assets/brand/r46/intro/pin.webp'),
  smile: require('../../../assets/brand/r46/intro/smile.webp'), full: require('../../../assets/brand/r46/intro/full.webp'),
};
export const R46_INTRO_ASSETS: number[] = Object.values(art);
/** Drawing only. Caller owns optional playback, skip, reduced motion, and navigation. */
export function R46IntroArtwork({time,width,height,end}:{time:number;width:number;height:number;end:R46Rect}) {
  const id=useId().replace(/[^a-zA-Z0-9-]/g,'');
  if(width<=0||height<=0||end.width<=0)return null;
  const f=r46Frame(time,width,height,end);
  const joinedId=`r46-${id}-joined`,smileId=`r46-${id}-smile`;
  const circles=f.circles.map(({x,y,r})=>`M${x-r} ${y}a${r} ${r} 0 1 0 ${2*r} 0a${r} ${r} 0 1 0 ${-2*r} 0Z`).join('');
  const [smileX,smileY,smileW,smileH]=R46_ATLAS.smile;
  return <Svg width={width} height={height} viewBox={`0 0 ${width} ${height}`} accessible={false}>
    <Rect width={width} height={height} fill="#fff" />
    <Defs>
      {circles ? <ClipPath id={joinedId}><Path d={circles} fillRule="nonzero" /></ClipPath> : null}
      {f.smile>0&&f.smile<1 ? <ClipPath id={smileId}><Rect x={smileX+smileW*(1-f.smile)/2} y={smileY-1} width={smileW*f.smile} height={smileH+2} /></ClipPath> : null}
    </Defs>
    <G transform={`translate(${f.x} ${f.y}) scale(${f.scale})`}>
      {f.layers.map(layer=>{const [x,y,w,h]=R46_ATLAS[layer.name];const clip=layer.name==='joined'&&circles?joinedId:layer.name==='smile'&&f.smile<1?smileId:null;
        return <G key={layer.name} opacity={layer.opacity} transform={`translate(${layer.tx+layer.cx} ${layer.ty+layer.cy}) scale(${layer.sx} ${layer.sy}) translate(${-layer.cx} ${-layer.cy})`} clipPath={clip?`url(#${clip})`:undefined}>
          <Image href={art[layer.name]} x={x} y={y} width={w} height={h} preserveAspectRatio="none" />
        </G>;
      })}
    </G>
  </Svg>;
}
