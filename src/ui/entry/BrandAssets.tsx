import Svg, { G, Image } from 'react-native-svg';
import { Platform } from 'react-native';
import { brandParts } from './spojBrandData';
import { BRAND_PARTS } from './spojBrandMath';
import { BrandMaterialDefs, BrandMaterialPath, useBrandMaterialId } from './BrandMaterial';
const R46_SYMBOL = require('../../../assets/brand/r46/symbol.png');
const R46_LOGO = require('../../../assets/brand/r46/logo.png');

export function BrandMark({ size = 58 }: { size?: number }) {
  const material = useBrandMaterialId();
  // Optical symbol at map/auth sizes: crisp and synchronous for native snapshots.
  if (size >= 48) return <Svg width={size} height={size * 646 / 615} viewBox="0 0 615 646" aria-hidden accessible={Platform.OS === 'web' ? undefined : false}>
    <Image href={R46_SYMBOL} width={615} height={646} />
  </Svg>;
  return <Svg width={size} height={size * 291 / 280} viewBox="0 0 280 291" aria-hidden accessible={Platform.OS === 'web' ? undefined : false}>
    <BrandMaterialDefs id={material} />
    <G>{BRAND_PARTS.map((part, index) => <G key={index} transform={`translate(${part[0]} ${part[1]})`}>
      {brandParts[index].map((path, key) => <BrandMaterialPath key={key} id={material} {...path} small={size < 40} />)}
    </G>)}</G>
  </Svg>;
}

export function BrandLockup({ width = 156 }: { width?: number }) {
  return <Svg width={width} height={width * 724 / 2322} viewBox="0 0 2322 724" accessible={Platform.OS === 'web' ? undefined : true} accessibilityRole="image" accessibilityLabel="USKOČI">
    <Image href={R46_LOGO} width={2322} height={724} />
  </Svg>;
}
