import { useState } from 'react'
import { StyleSheet, TextInput, View } from 'react-native'
import { MagnifyingGlassIcon, XIcon } from 'phosphor-react-native'
import { useT } from '@/i18n'
import { color, type } from './theme'
import { IconButton } from './controls'

export function SearchBar({ text, change, hint, testID, autoFocus = false, limit = 100 }: {
  text: string; change: (value:string) => void; hint:string; testID?:string; autoFocus?:boolean; limit?:number
}) {
  const t = useT()
  const [focused, focus] = useState(false)
  return <View style={[s.field,focused && s.active]}>
    <MagnifyingGlassIcon size={20} color={focused?color.green:color.secondary} />
    <TextInput value={text} onChangeText={change} onFocus={() => focus(true)} onBlur={() => focus(false)}
      testID={testID} maxLength={limit} autoFocus={autoFocus} style={s.input} selectionColor={color.green}
      placeholder={hint} placeholderTextColor={color.secondary} accessibilityLabel={hint}
      autoCapitalize="none" autoCorrect={false} returnKeyType="search" />
    {!!text && <IconButton icon={XIcon} size={18} label={t('Obrišite pretragu')} onPress={() => change('')} plain />}
  </View>
}
const s = StyleSheet.create({
  field:{ flexDirection:'row',alignItems:'center',gap:9,minHeight:47,borderRadius:25,borderWidth:1,
    borderColor:color.line,backgroundColor:color.wash,paddingLeft:15,paddingRight:3 },
  active:{ borderColor:color.green,backgroundColor:color.paper },
  input:{ ...type.body,flex:1,paddingVertical:9,minHeight:45 },
})
