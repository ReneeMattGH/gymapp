import { useRouter } from 'expo-router';
import { ArrowUpRight, CircleCheck, Database, KeyRound, Server, Terminal, Triangle } from 'lucide-react-native';
import React, { useCallback, useState } from 'react';
import { Linking, StyleSheet, View } from 'react-native';

import { Button } from '@/components/ui/Button';
import { Card } from '@/components/ui/Card';
import { Screen } from '@/components/ui/Screen';
import { Text } from '@/components/ui/Text';
import { Wordmark } from '@/components/ui/Brand';
import { checkSupabaseConnection, type CheckResult } from '@/lib/connectionCheck';
import { useTheme } from '@/theme/ThemeProvider';
import { radii, spacing } from '@/theme/tokens';

const steps = [
  {
    icon: Database,
    title: 'Create the Supabase project',
    body: 'Every account, plan, and workout is stored in Supabase. Create a project, then open Project Settings → API for the URL and anon key.',
  },
  {
    icon: Server,
    title: 'Apply the database schema',
    body: 'Run the SQL in /supabase/migrations in order from the Supabase SQL editor, or use the Supabase CLI to push them. Deploy the delete-account function too.',
  },
  {
    icon: KeyRound,
    title: 'Add the client credentials',
    body: 'Put the project URL and anon key in .env. The anon key is safe in the client; never ship a service-role key.',
  },
];

const envSnippet = `EXPO_PUBLIC_SUPABASE_URL=https://xxxx.supabase.co
EXPO_PUBLIC_SUPABASE_ANON_KEY=eyJhbGci...`;

export default function SetupScreen() {
  const { colors } = useTheme();
  const router = useRouter();
  const [checking, setChecking] = useState(false);
  const [result, setResult] = useState<CheckResult | null>(null);

  const runCheck = useCallback(async () => {
    if (checking) return;
    setChecking(true);
    setResult(null);
    try {
      const next = await checkSupabaseConnection();
      setResult(next);
      if (next.state === 'ok') {
        setTimeout(() => router.replace('/'), 900);
      }
    } finally {
      setChecking(false);
    }
  }, [checking, router]);

  const isOk = result?.state === 'ok';
  const ResultIcon = isOk ? CircleCheck : Triangle;
  const resultColor = isOk ? colors.success : colors.danger;

  return (
    <Screen scroll bottomInset={spacing.xxxl}>
      <View style={styles.brand}>
        <Wordmark />
      </View>

      <View style={styles.header}>
        <View style={[styles.badge, { backgroundColor: colors.accentSoft, borderColor: colors.accentBorder }]}>
          <Text variant="overline" color={colors.accentText}>
            Setup required
          </Text>
        </View>
        <Text variant="display">Connect Forma to your database.</Text>
        <Text variant="body" color={colors.textSecondary}>
          Accounts, saved plans, and workout history live in your Supabase project. Finish the
          configuration below, then run the check.
        </Text>
      </View>

      <Card style={styles.card}>
        {steps.map((step, index) => (
          <View key={step.title} style={styles.step}>
            <View style={[styles.stepIcon, { backgroundColor: colors.surfaceRaised, borderColor: colors.border }]}>
              <step.icon size={18} color={colors.accentText} />
            </View>
            <View style={styles.stepText}>
              <Text variant="subheading">
                {index + 1}. {step.title}
              </Text>
              <Text variant="caption" style={{ marginTop: 4 }}>
                {step.body}
              </Text>
            </View>
          </View>
        ))}
      </Card>

      <View style={styles.section}>
        <Text variant="overline" color={colors.textSecondary}>
          .env
        </Text>
        <View style={[styles.code, { backgroundColor: colors.surface, borderColor: colors.border }]}>
          <Terminal size={16} color={colors.accentText} style={styles.codeIcon} />
          <Text style={styles.codeText} color={colors.textSecondary}>
            {envSnippet}
          </Text>
        </View>
        <Text variant="caption" color={colors.textTertiary}>
          Restart the dev server after editing .env: npx expo start -c
        </Text>
      </View>

      {result ? (
        <Card style={[styles.result, { borderColor: resultColor }]}>
          <View style={styles.resultHead}>
            <ResultIcon size={18} color={resultColor} />
            <Text variant="subheading" color={resultColor}>
              {result.title}
            </Text>
          </View>
          <Text variant="caption" style={{ marginTop: spacing.xs }}>
            {result.detail}
          </Text>
        </Card>
      ) : null}

      <View style={styles.actions}>
        <Button
          label={checking ? 'Checking…' : 'Check configuration again'}
          onPress={runCheck}
          loading={checking}
          fullWidth
        />
        <Button
          label="Open Supabase dashboard"
          variant="outline"
          icon={<ArrowUpRight size={17} color={colors.text} />}
          onPress={() => Linking.openURL('https://supabase.com/dashboard')}
          fullWidth
        />
      </View>
    </Screen>
  );
}

const styles = StyleSheet.create({
  brand: { marginBottom: spacing.lg },
  header: { gap: spacing.sm, marginBottom: spacing.sm },
  badge: {
    alignSelf: 'flex-start',
    paddingHorizontal: 10,
    paddingVertical: 5,
    borderRadius: radii.pill,
    borderWidth: StyleSheet.hairlineWidth,
  },
  card: { gap: spacing.xl },
  step: { flexDirection: 'row', gap: spacing.md },
  stepIcon: {
    width: 38,
    height: 38,
    borderRadius: radii.md,
    alignItems: 'center',
    justifyContent: 'center',
    borderWidth: StyleSheet.hairlineWidth,
  },
  stepText: { flex: 1 },
  section: { gap: spacing.sm },
  code: {
    borderRadius: radii.md,
    borderWidth: StyleSheet.hairlineWidth,
    padding: spacing.md,
    flexDirection: 'row',
    gap: spacing.sm,
  },
  codeIcon: { marginTop: 2 },
  codeText: { fontFamily: 'Inter_400Regular', fontSize: 11.5, lineHeight: 18, flex: 1 },
  result: { gap: spacing.xs, borderWidth: 1 },
  resultHead: { flexDirection: 'row', alignItems: 'center', gap: spacing.sm },
  actions: { gap: spacing.sm, marginTop: spacing.xs },
});
