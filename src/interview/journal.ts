import { vault } from '@/data/client'
import { createEntries } from './entries'
import type { Role } from './models'

const entries = createEntries(vault)
export const interviewJournal = entries.scope
export const forgetAccountInterviews = entries.forgetAccount
export const forgetInterview = (userId:string,role:Role,id:string) => entries.scope(userId,role).forget(id)
