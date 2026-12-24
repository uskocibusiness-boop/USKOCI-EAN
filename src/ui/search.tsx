import { useRef, useState, type ComponentRef } from 'react'
import { StyleSheet, TextInput, View } from 'react-native'
import { MagnifyingGlassIcon, XIcon } from '@/ui/icons'
import { useT } from '@/i18n'
import { color, type } from './theme'
import { IconButton } from './controls'

export function SearchBar({ text, change, hint, testID, accessibilityLabel=hint, onFocusChange, limit = 100 }: {
  text: string; change: (value:string) => void; hint:string; testID?:string; limit?:number
  accessibilityLabel?:string; onFocusChange?:(focused:boolean)=>void
}) {
  const t = useT()
  const input=useRef<ComponentRef<typeof TextInput>>(null)
  const [focused, focus] = useState(false)
  const setFocus=(next:boolean)=>{focus(next);onFocusChange?.(next)}
  return <View style={[s.field,focused && s.active]}>
    <MagnifyingGlassIcon size={20} color={focused?color.green:color.secondary} />
    <TextInput ref={input} value={text} onChangeText={change} onFocus={() => setFocus(true)} onBlur={() => setFocus(false)}
      testID={testID} maxLength={limit} style={s.input} selectionColor={color.green}
      placeholder={hint} placeholderTextColor={color.secondary} accessibilityLabel={accessibilityLabel}
      autoCapitalize="none" autoCorrect={false} returnKeyType="search" />
    {!!text && <IconButton icon={XIcon} size={18} label={t('Obrišite pretragu')}
      onPress={() => {input.current?.focus();change('')}} plain />}
  </View>
}
const s = StyleSheet.create({
  field:{ flexDirection:'row',alignItems:'center',gap:9,minHeight:48,borderRadius:25,borderWidth:1,
    borderColor:color.line,backgroundColor:color.wash,paddingLeft:15,paddingRight:3 },
  active:{ borderColor:color.green,backgroundColor:color.paper },
  input:{ ...type.body,flex:1,paddingVertical:9,minHeight:45 },
})
