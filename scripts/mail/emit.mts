// Machine-readable templates only. No address, account or token inputs.
import { nativeMail } from './templates.ts'
process.stdout.write(JSON.stringify(nativeMail()))
