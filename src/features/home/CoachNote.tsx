import { useRouter } from 'expo-router';
import { Sparkles } from 'lucide-react-native';
import React, { useMemo } from 'react';
import { Pressable, StyleSheet, View } from 'react-native';

import { Card } from '@/components/ui/Card';
import { Text } from '@/components/ui/Text';
import { localDailyInsight } from '@/lib/insight';
import { useApp } from '@/state/AppProvider';
import { useTheme } from '@/theme/ThemeProvider';
import { radii, spacing } from '@/theme/tokens';

export function CoachNote() {
  const { profile, preferences, plan, sessions } = useApp();
  const { colors } = useTheme();
  const router = useRouter();

  const text = useMemo(
    () =>
      profile && preferences
        ? localDailyInsight({ profile, preferences, plan, sessions })
        : '',
    [profile, preferences, plan, sessions],
  );

  return (
    <Card padded={false} style={styles.card}>
      <View style={styles.header}>
        <View style={[styles.icon, { backgroundColor: colors.accentSoft, borderColor: colors.accentBorder }]}>
          <Sparkles size={17} color={colors.accentText} strokeWidth={2.1} />
        </View>
        <View style={styles.flex}>
          <Text variant="overline" color={colors.textTertiary}>
            Coach note
          </Text>
        </View>
      </View>

      <Text variant="body" color={colors.textSecondary} style={styles.body}>
        {text}
      </Text>

      <Text variant="caption" color={colors.textTertiary} style={styles.hint}>
        Built from your saved training data.
      </Text>

      <Pressable
        onPress={() => router.push('/(tabs)/coach')}
        accessibilityRole="button"
        style={({ pressed }) => [styles.action, { opacity: pressed ? 0.65 : 1 }]}
      >
        <Text variant="label" color={colors.accentText}>
          Ask your coach
        </Text>
        <Text variant="label" color={colors.accentText}>
          →
        </Text>
      </Pressable>
    </Card>
  );
}

const styles = StyleSheet.create({
  card: { padding: spacing.lg, gap: spacing.sm },
  header: { flexDirection: 'row', alignItems: 'center', gap: spacing.sm },
  flex: { flex: 1 },
  icon: {
    width: 32,
    height: 32,
    borderRadius: radii.md,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  body: { lineHeight: 22 },
  hint: { fontSize: 11.5, lineHeight: 16 },
  action: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 6,
    alignSelf: 'flex-start',
    paddingTop: spacing.xs,
  },
});
