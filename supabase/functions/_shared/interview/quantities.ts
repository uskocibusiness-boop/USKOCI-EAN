// Keep the unit attached to the selected quantity in short corrections.
// This function sees folded words, optionally with spoken numbers expanded.
// It does not infer a unit when neither side supplies one.
const number = /(\d+(?:[.,]\d+)*)/.source
const unit = /([a-z]+|€)/.source
const sharedUnit = /^(?:ljud\w*|osob\w*|oseb\w*|lic[ae]|luge|lugje|radnik\w*|majstor\w*|covje?k\w*|workers?|people|persons?|punetore?|persona|sat\w*|cas\w*|ure?|uro|ora|ore|h|hours?|min\w*|rsd|din\w*|eur|evra|euro|bam|km|mkd|denari|lek\w*|all|€|kilomet\w*)$/
const instead = /(?:umesto|umjesto|namesto(?: toa)?|instead of|ne vend te)/.source
const reject = /(?:ne|nije|nisu|namesto|not|jo|nuk)/.source
const affirmative = /(?:nego|vec|tuku|ampak|but|por|ipak|neka bude|treba(?:ju)?|zelim|sada|now|actually|samo|only)/.source
const join = '(?:\\s*,\\s*|\\s+)'
const end = '(?=\\s*(?:[.,;!?](?!\\d)|$))'
const beforeUnit = new RegExp('\\b' + number + '\\s+' + instead + '\\s+' + number + '(?=\\s*' + unit + ')','g')
const oldFirst = new RegExp('\\b(?:' + instead + '|' + reject + ')\\s+' + number + '\\s*' + unit
  + join + '(?:' + affirmative + '\\s+)?' + number + end,'g')
const withBothUnits = new RegExp('\\b(?:' + instead + '|' + reject + ')\\s+' + number + '\\s*' + unit
  + join + '(?:' + affirmative + '\\s+)?' + number + '\\s*' + unit + '\\b','g')

export function revisedQuantity(value:string):string {
  return value
    .replace(beforeUnit,'$1')
    .replace(withBothUnits,(phrase:string,_old:string,first:string,next:string,last:string) =>
      first === last && sharedUnit.test(first) ? next+' '+last : phrase)
    .replace(oldFirst,(phrase:string,_old:string,measure:string,next:string) =>
      sharedUnit.test(measure) ? next+' '+measure : phrase)
}

// A pair without units can be grounded in a previously stated amount. Require
// an exact comparison, not the largest number or a free-standing numeral.
const oldLast = new RegExp('^' + number + '\\s+' + instead + '\\s+' + number + end)
const oldLeading = new RegExp('^(?:' + instead + '|' + reject + ')\\s+' + number + join
  + '(?:' + affirmative + '\\s+)?' + number + end)

export function amountContrast(text:string): { previous:string; next:string } | undefined {
  const reverse = oldLast.exec(text)
  if (reverse) return { previous:reverse[2]!, next:reverse[1]! }
  const forward = oldLeading.exec(text)
  if (forward) return { previous:forward[1]!, next:forward[2]! }
}
