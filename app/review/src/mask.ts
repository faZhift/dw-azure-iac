// Card numbers are shown masked (design section 5.3): any 13 to 19 digit
// number that passes the Luhn check keeps only its last four digits. The
// lab's documents hold only the card brands' published test numbers, but
// review never shows a full card number, test or not.

function luhn(digits: string): boolean {
  let sum = 0;
  for (let i = 0; i < digits.length; i++) {
    let d = Number(digits[digits.length - 1 - i]);
    if (i % 2 === 1) {
      d *= 2;
      if (d > 9) d -= 9;
    }
    sum += d;
  }
  return sum % 10 === 0;
}

export function maskCardNumbers(text: string): string {
  return text.replace(/\b\d(?:[ -]?\d){12,18}\b/g, (match) => {
    const digits = match.replace(/[ -]/g, '');
    if (digits.length < 13 || digits.length > 19 || !luhn(digits)) return match;
    let keep = 4;
    let out = '';
    for (let i = match.length - 1; i >= 0; i--) {
      const c = match.charAt(i);
      if (c >= '0' && c <= '9') {
        out = (keep > 0 ? c : '*') + out;
        keep--;
      } else {
        out = c + out;
      }
    }
    return out;
  });
}
