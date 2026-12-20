import { StyleSheet, View } from 'react-native'
import { T, Touch } from './controls'
import { color } from './theme'

export function SwitchTabs({ first,second,active,change,prefix }: {
  first:string; second:string; active:boolean; change:(first:boolean)=>void; prefix:string
}) {
  return <View style={s.line} accessibilityRole="tablist">
    {[first,second].map((label,i) => {
      const selected = active === (i===0)
      return <Touch key={i} quiet testID={prefix+(i===0?'-current':'-previous')} accessibilityRole="tab"
        accessibilityState={{selected}} onPress={() => change(i===0)} style={[s.tab,selected && s.selected]}>
        <T tone={selected?'action':'body'} ink={selected?color.green:color.secondary} style={{textAlign:'center'}}>{label}</T>
      </Touch>
    })}
  </View>
}
const s=StyleSheet.create({
  line:{flexDirection:'row',borderBottomWidth:StyleSheet.hairlineWidth,borderColor:color.line},
  tab:{flex:1,minHeight:49,alignItems:'center',justifyContent:'center',padding:8,borderBottomWidth:2,borderBottomColor:'transparent'},
  selected:{borderBottomColor:color.green},
})
