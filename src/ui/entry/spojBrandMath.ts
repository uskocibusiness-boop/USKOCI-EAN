/** Existing native brand geometry, retained until its connected entry redesign. No navigation or state writes.
 * Coordinates supplied by the caller must be measured in the same coordinate space.
 * This is a reference adapter, not a replacement for existing native entry hooks.
 */
export type Box = Readonly<{x:number;y:number;width:number;height:number}>;
export type PartFrame = Readonly<{opacity:number;dx:number;dy:number;sx:number;sy:number;cx:number;cy:number}>;
export const INTRO_DURATION_MS=4380;
export const BRAND_PARTS=[[96.64952,157.7662,85.75324,25.1105],[118.91685,95.22816,40.74465,60.16967],[0,0,73.90841,75.32996],[207.03856,0,72.96145,75.32996],[94.75478,259.15366,39.3231,31.74294],[1.42137,85.75319,179.08589,205.14331],[116.54833,85.75319,161.08244,180.0336]] as const;
