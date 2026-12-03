// Launch benchmark app, NitroUI version. Same screen as the React Native version (bench-shared/rn/App.tsx).
import { ScrollView, ScrollViewContent, Text, View } from 'nitro-ui-renderer'
import type { ViewProps } from 'nitro-ui-renderer'
type LayoutStyleProps = NonNullable<ViewProps['layout']>
import { CATEGORIES, RESTAURANTS, TABS, type Restaurant } from './data'

const TOP = 62 // fixed safe-area values so both apps lay out the same screen
const BOTTOM = 34
const flex: LayoutStyleProps = { flex: 1 }
const row: LayoutStyleProps = { flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between' }

function Header() {
  return (
    <View layout={{ flexDirection: 'row', alignItems: 'center', paddingHorizontal: 16, paddingBottom: 12 }}>
      <View layout={flex}>
        <Text fontSize={13} color="#6B6B6B">Deliver to</Text>
        <Text fontSize={17} fontWeight="semibold" color="#111111" layout={{ marginTop: 2 }}>Home · 221B Baker Street ▾</Text>
      </View>
      <View
        style={{ cornerRadius: 20, background: '#FF5A3C' }}
        layout={{ width: 40, height: 40, justifyContent: 'center', alignItems: 'center' }}>
        <Text fontSize={15} fontWeight="bold" color="#FFFFFF">JD</Text>
      </View>
    </View>
  )
}

function SearchBar() {
  return (
    <View
      style={{ cornerRadius: 12, background: '#F2F2F4' }}
      layout={{ flexDirection: 'row', alignItems: 'center', marginHorizontal: 16, paddingHorizontal: 14, height: 44 }}>
      <Text fontSize={15} layout={{ marginRight: 8 }}>🔍</Text>
      <Text fontSize={15} color="#8A8A8E">Search restaurants or dishes</Text>
    </View>
  )
}

function Categories() {
  return (
    <ScrollView showsHorizontalScrollIndicator={false} layout={{ flex: 0 }}>
      <ScrollViewContent layout={{ flexDirection: 'row', paddingHorizontal: 12, paddingVertical: 16 }}>
        {CATEGORIES.map(c => (
          <View key={c.id} layout={{ alignItems: 'center', width: 72 }}>
            <View
              style={{ cornerRadius: 28, background: c.tint }}
              layout={{ width: 56, height: 56, justifyContent: 'center', alignItems: 'center' }}>
              <Text fontSize={26}>{c.emoji}</Text>
            </View>
            <Text fontSize={12} color="#333333" layout={{ marginTop: 6 }}>{c.label}</Text>
          </View>
        ))}
      </ScrollViewContent>
    </ScrollView>
  )
}

function Promo() {
  return (
    <View
      style={{ cornerRadius: 16, background: '#1F2A44' }}
      layout={{ flexDirection: 'row', alignItems: 'center', marginHorizontal: 16, padding: 16 }}>
      <View layout={flex}>
        <Text fontSize={18} fontWeight="bold" color="#FFFFFF">50% off your first 3 orders</Text>
        <Text fontSize={13} color="#C9D1E3" layout={{ marginTop: 4 }}>Use code HELLO50 at checkout. Up to $15 per order.</Text>
        <View
          style={{ cornerRadius: 18, background: '#FFD166' }}
          layout={{ alignSelf: 'flex-start', marginTop: 12, paddingHorizontal: 14, paddingVertical: 8 }}>
          <Text fontSize={14} fontWeight="semibold" color="#1F2A44">Order now</Text>
        </View>
      </View>
      <Text fontSize={48} layout={{ marginLeft: 12 }}>🛵</Text>
    </View>
  )
}

function SectionHeader({ title }: { title: string }) {
  return (
    <View layout={{ ...row, paddingHorizontal: 16, paddingTop: 24, paddingBottom: 8 }}>
      <Text fontSize={20} fontWeight="bold" color="#111111">{title}</Text>
      <Text fontSize={15} color="#FF5A3C">See all</Text>
    </View>
  )
}

function RestaurantCard({ r }: { r: Restaurant }) {
  return (
    <View
      style={{ cornerRadius: 16, background: '#FFFFFF', borderColor: '#ECECEC' }}
      layout={{ marginHorizontal: 16, marginTop: 12, borderWidth: 1, overflow: 'hidden' }}>
      <View style={{ background: r.tint }} layout={{ height: 150, justifyContent: 'center', alignItems: 'center' }}>
        <Text fontSize={64}>{r.emoji}</Text>
        {r.promo != null ? (
          <View
            style={{ cornerRadius: 12, background: '#FFFFFF' }}
            layout={{ position: 'absolute', top: 12, left: 12, paddingHorizontal: 10, paddingVertical: 5 }}>
            <Text fontSize={12} fontWeight="bold" color="#E63946">{r.promo}</Text>
          </View>
        ) : null}
        <View
          style={{ cornerRadius: 17, background: '#FFFFFF' }}
          layout={{ position: 'absolute', top: 10, right: 10, width: 34, height: 34, justifyContent: 'center', alignItems: 'center' }}>
          <Text fontSize={18} color="#111111">♡</Text>
        </View>
      </View>
      <View layout={{ padding: 12 }}>
        <View layout={row}>
          <Text fontSize={17} fontWeight="semibold" color="#111111" numberOfLines={1} layout={{ flex: 1, marginRight: 8 }}>
            {r.name}
          </Text>
          <View style={{ cornerRadius: 10, background: '#EEF7EE' }} layout={{ paddingHorizontal: 8, paddingVertical: 3 }}>
            <Text fontSize={13} fontWeight="semibold" color="#1E7B34">{'★ ' + r.rating}</Text>
          </View>
        </View>
        <Text fontSize={13} color="#6B6B6B" layout={{ marginTop: 4 }}>
          {r.cuisine + ' · ' + r.price + ' · ' + r.reviews + ' ratings'}
        </Text>
        <View layout={row}>
          <Text fontSize={13} color="#6B6B6B" layout={{ marginTop: 4 }}>{r.eta + ' · ' + r.distance}</Text>
          {r.freeDelivery ? (
            <View style={{ cornerRadius: 8, background: '#FFF1EC' }} layout={{ paddingHorizontal: 8, paddingVertical: 3, marginTop: 4 }}>
              <Text fontSize={12} fontWeight="semibold" color="#FF5A3C">Free delivery</Text>
            </View>
          ) : null}
        </View>
      </View>
    </View>
  )
}

function TabBar() {
  return (
    <View
      style={{ background: '#FAFAFA' }}
      layout={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: 50 + BOTTOM, paddingBottom: BOTTOM, flexDirection: 'row' }}>
      <View style={{ background: '#E5E5E5' }} layout={{ position: 'absolute', left: 0, right: 0, top: 0, height: 1 }} />
      {TABS.map((t, i) => (
        <View key={t.id} layout={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>
          <Text fontSize={20}>{t.emoji}</Text>
          <Text
            fontSize={11}
            color={i === 0 ? '#FF5A3C' : '#8A8A8E'}
            fontWeight={i === 0 ? 'semibold' : 'regular'}
            layout={{ marginTop: 2 }}>
            {t.label}
          </Text>
        </View>
      ))}
    </View>
  )
}

export function App() {
  return (
    <View style={{ background: '#FFFFFF' }} layout={{ flex: 1 }}>
      <ScrollView contentInsetAdjustmentBehavior="never">
        <ScrollViewContent layout={{ paddingTop: TOP, paddingBottom: 84 + BOTTOM }}>
          <Header />
          <SearchBar />
          <Categories />
          <Promo />
          <SectionHeader title="Popular near you" />
          {RESTAURANTS.map(r => (
            <RestaurantCard key={r.id} r={r} />
          ))}
        </ScrollViewContent>
      </ScrollView>
      <TabBar />
    </View>
  )
}
