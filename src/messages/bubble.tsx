import { memo } from 'react'
import { StyleSheet, View } from 'react-native'
import { ArrowBendUpLeftIcon, CheckIcon, ChecksIcon } from '@/ui/icons'
import { useLocale, useT } from '@/i18n'
import { Portrait } from '@/account/shared'
import { MediaPhoto, VoicePlayer } from '@/media'
import { T, Touch } from '@/ui/controls'
import { color } from '@/ui/theme'
import { dayLabel, grouping, postTime, type ApplicationNote, type delivery, type Post } from './models'
import { Quote } from './quote'

type Status=ReturnType<typeof delivery>
export function Receipt({ status }: { status:Status }) {
  const t=useT()
  if (!status) return null
  const read=status==='read'
  const Icon=read ? ChecksIcon : CheckIcon
  return <View accessible accessibilityLabel={read?t('Pročitano'):t('Poslato')}>
    <Icon size={17} weight="bold" color={read?color.green:color.secondary}/>
  </View>
}

// Not a post. The entry has no read check, report action or reply id.
export function SubmissionBubble({note,owner,partner}: {
  note:ApplicationNote; owner:boolean; partner:Post['author']|null
}) {
  const {t,language}=useLocale()
  const date=dayLabel(note.at,language,t('Danas'),t('Juče'))
  return <View style={[s.line,!owner&&s.right,s.first]} testID="thread-application-note">
    {owner && <View style={s.portrait}>
      <Portrait flat size={33} name={partner?.name || t('Bivši korisnik')} avatarId={partner?.avatarId??null}/>
    </View>}
    <View style={[s.bubble,owner?s.theirs:s.mine,owner?s.theirTail:s.mineTail]}>
      <T tone="label" ink={color.green}>{t('Poruka uz prijavu')}</T>
      <T selectable>{note.text}</T>
      <T tone="small" muted style={s.time}>{date} · {postTime(note.at,language)}</T>
    </View>
  </View>
}

export const Bubble=memo(function Bubble({ message:p, older, newer, status, group, select,
  photoWidth, unread, nextUnread, partner, showOriginal, marked, playingInSheet, writable }: {
  message:Post; older?:Post; newer?:Post; status:Status; group:boolean; select:(id:string)=>void
  photoWidth:number; unread:boolean; nextUnread:boolean
  partner:string|null; showOriginal:(id:string)=>void; marked:boolean; playingInSheet:boolean; writable:boolean
}) {
  const {language,t}=useLocale()
  const {day,start,end}=grouping(p,older,newer,unread,nextUnread)
  const author=p.author.name || t('Bivši korisnik')
  const picture=p.kind==='MESSAGE_PHOTO' ? p.mediaId : null
  const choose=() => select(p.id)
  return <View>
    {day && <View style={s.date}><T tone="label" muted>
      {dayLabel(p.at,language,t('Danas'),t('Juče'))}
    </T></View>}
    {unread && <View style={s.separator}>
      <View style={s.rule}/><T ink={color.green} tone="label">{t('Nepročitane poruke')}</T><View style={s.rule}/>
    </View>}
    <View style={[s.line,p.mine&&s.right,start&&s.first,marked&&s.marked]} testID={'post-'+p.id}>
      {!p.mine && <View style={s.portrait}>
        {end && <Portrait flat size={33} name={author} avatarId={p.author.avatarId}/>}
      </View>}
      <View style={[s.bubble,p.mine?s.mine:s.theirs,end&&(p.mine?s.mineTail:s.theirTail),!!picture&&s.picture]}>
        {group && !p.mine && start && <T tone="label" ink={color.green}
          style={picture?s.pictureAuthor:undefined} numberOfLines={1}>{author}</T>}
        {!group && p.reply && <Quote reply={p.reply} partner={partner} testID={'quote-'+p.id}
          onPress={()=>showOriginal(p.id)}/>}
        <View style={s.body}>
          {p.kind==='TEXT' && p.text ?
            <T style={s.text} selectable={group} accessibilityRole={group?undefined:'button'}
              onPress={group?undefined:choose}
              onLongPress={!group||!p.mine?choose:undefined}>{p.text}</T> :
            picture ? <Touch quiet accessibilityLabel={t('Uvećajte fotografiju')} onPress={choose} onLongPress={choose}>
              <MediaPhoto mediaId={picture} label={t('Fotografija')}
                style={[s.photo,{width:photoWidth,height:Math.round(photoWidth*.91)}]}/>
            </Touch> :
            p.kind==='MESSAGE_VOICE' && p.mediaId ?
              <View style={s.voice}>
                {playingInSheet?<T muted tone="detail">{t('Glasovna poruka')}</T>:
                  <VoicePlayer mediaId={p.mediaId} durationMs={p.durationMs}/>}
                {!group && writable && <Touch quiet style={s.answer} testID={'voice-action-'+p.id}
                  accessibilityLabel={t('Odgovorite')} onPress={choose} onLongPress={choose}>
                  <ArrowBendUpLeftIcon color={color.green} size={20}/>
                </Touch>}
              </View> : null}
          <View style={[s.stamp,!!picture&&s.pictureTime]}>
            <T tone="small" muted style={s.time}>{postTime(p.at,language)}</T>
            <Receipt status={status}/>
          </View>
        </View>
      </View>
    </View>
  </View>
})

const s=StyleSheet.create({
  date:{alignSelf:'center',marginTop:14,marginBottom:5,paddingHorizontal:13,paddingVertical:5,
    borderRadius:18,backgroundColor:color.paper},
  separator:{flexDirection:'row',alignItems:'center',gap:12,marginVertical:11},
  rule:{height:StyleSheet.hairlineWidth,backgroundColor:color.strongLine,flex:1},
  line:{flexDirection:'row',alignItems:'flex-end',marginTop:3,gap:6},
  right:{justifyContent:'flex-end'},
  marked:{backgroundColor:color.warm,borderRadius:16},
  voice:{flexDirection:'row',alignItems:'center',gap:4,flexShrink:1,flexWrap:'wrap'},
  answer:{width:46,height:46,alignItems:'center',justifyContent:'center'},
  first:{marginTop:10},
  portrait:{width:33},
  bubble:{maxWidth:'84%',paddingHorizontal:12,paddingVertical:8,borderRadius:17,gap:4,flexShrink:1},
  body:{flexDirection:'row',alignItems:'flex-end',columnGap:8,rowGap:2,flexWrap:'wrap',justifyContent:'flex-end'},
  text:{maxWidth:'100%',flexGrow:1},
  mine:{backgroundColor:color.tint},
  theirs:{backgroundColor:color.wash,borderWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  mineTail:{borderBottomRightRadius:5},
  theirTail:{borderBottomLeftRadius:5},
  stamp:{gap:3,flexDirection:'row',alignItems:'center',paddingBottom:1},
  time:{fontVariant:['tabular-nums']},
  picture:{paddingHorizontal:4,paddingTop:4,paddingBottom:3},
  pictureAuthor:{paddingTop:3,paddingHorizontal:7,paddingBottom:3},
  photo:{borderRadius:13,backgroundColor:color.wash},
  pictureTime:{paddingRight:6},
})
