/** A public average keeps its available precision on every surface that shows it. */
export const publicRatingText = (value: number) => value.toLocaleString('sr-Latn-RS', {
  minimumFractionDigits: 1,
  maximumFractionDigits: 2,
});
