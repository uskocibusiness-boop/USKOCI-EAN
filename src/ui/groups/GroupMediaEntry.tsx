import type { ReactNode } from 'react';
import type { GroupMessage } from '../../data/groupConversationService';
import type { ReceiptAccount } from '../../data/serverReceipt';
import type { GroupAttachmentBubbleProps } from './GroupMediaUI';
export type GroupMediaSlots={attachment:(message:GroupMessage,common:GroupAttachmentBubbleProps)=>ReactNode;recovery:ReactNode;composer:ReactNode};
export type GroupMediaInput={account:ReceiptAccount;groupId:string|null;writable:boolean;current():boolean;sent():void|Promise<void>};
const EMPTY:GroupMediaSlots={attachment:()=>null,recovery:null,composer:null};
/** A disabled build never imports native picker, recorder or player modules. */
export function GroupMediaEntry({input,children}:{input:GroupMediaInput;children:(slots:GroupMediaSlots)=>ReactNode}){
 if(process.env.EXPO_PUBLIC_GROUP_MEDIA!=='1')return <>{children(EMPTY)}</>;
 // The build flag is the package admission boundary; the enabled component owns all hooks.
 // eslint-disable-next-line @typescript-eslint/no-require-imports
 const {GroupMediaEnabled}=require('./GroupMediaUI') as typeof import('./GroupMediaUI');
 return <GroupMediaEnabled input={input}>{children}</GroupMediaEnabled>;
}
