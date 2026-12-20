import type { TranslationCatalog } from '../region/index.ts'
import { access } from './strings/access.ts'
import { account } from './strings/account.ts'
import { alerts } from './strings/alerts.ts'
import { consent } from './strings/consent.ts'
import { controls } from './strings/controls.ts'
import { entry } from './strings/entry.ts'
import { errors } from './strings/errors.ts'
import { maps } from './strings/maps.ts'
import { media } from './strings/media.ts'
import { menu } from './strings/menu.ts'
import { shared } from './strings/shared.ts'
import { welcome } from './strings/welcome.ts'

export const sections = { access, account, alerts, consent, controls, entry, errors, maps, media, menu, shared, welcome }
export const catalog: TranslationCatalog = Object.assign(Object.create(null), ...Object.values(sections))
