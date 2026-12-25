import { ScrollView, StyleSheet, View } from 'react-native'
import { router } from 'expo-router'
import { useT } from '@/i18n'
import { JobCard } from '@/jobs/card'
import type { JobCardData } from '@/jobs/models'
import { Button, LinkButton, T } from '@/ui/controls'
import { ListLoading, Reveal } from '@/ui/loading'
import { Sheet } from '@/ui/page'
import { card } from '@/ui/theme'

type Props = {
  job?: JobCardData; waiting: boolean; failed: boolean; height: number; bottom: number
  pane: number; top: number
  dismiss: () => void; retry: () => void; measure: (height: number) => void
}

export function RemoteSelection({ job, dismiss }: Pick<Props, 'job' | 'dismiss'>) {
  const t = useT()
  return <Sheet visible={!!job} title={t('Na daljinu')} onClose={dismiss}>
    {job && <JobCard job={job} selected compact onPress={() => {
      dismiss()
      router.push('/zadatak/' + job.id)
    }} />}
  </Sheet>
}

export function SelectedCard({ job, waiting, failed, height, bottom, pane, top, dismiss, retry, measure }: Props) {
  const t = useT()
  return <View style={[s.peek, pane ? { left: 0, top, width: pane } : { bottom }, { maxHeight: height }]}
    testID="map-selection" onLayout={e => { if (job) measure(Math.ceil(e.nativeEvent.layout.height)) }}>
    <ScrollView contentContainerStyle={[s.padding, pane > 0 && s.side]} showsVerticalScrollIndicator={false}>
      {job ? <Reveal><JobCard job={job} selected compact onDismiss={dismiss} /></Reveal> :
        <View style={s.problem}>
          {waiting ? <ListLoading count={1} variant="tasks" /> : <>
            <T>{failed ? t('Podaci nisu učitani') : t('Zadatak više nije u ovoj pretrazi.')}</T>
            {failed && <Button variant="soft" label={t('Pokušajte ponovo')} onPress={retry} />}
          </>}
          <LinkButton label={t('Zatvorite')} onPress={dismiss} />
        </View>}
    </ScrollView>
  </View>
}

const s = StyleSheet.create({
  peek: { position: 'absolute', width: '100%', alignSelf: 'center', maxWidth: 640 },
  padding: { paddingHorizontal: 15, paddingBottom: 14, paddingTop: 8 },
  side: { paddingHorizontal: 10, paddingVertical: 6 },
  problem: { ...card, padding: 18, alignItems: 'center', gap: 8 },
})
