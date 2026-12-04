import { useEffect, useMemo, useState, type ReactNode } from "react";
import { Linking, Platform } from "nitro-ui-core";
import { isLiquidGlassSupported, LiquidGlassView } from "nitro-ui-glass";
import {
  createBottomTabNavigator,
  createStackNavigator,
  NavigationContainer,
  useNavigation,
  useRoute,
  type StackNavigationProp,
} from "nitro-ui-navigation";
import {
  ScrollView,
  ScrollViewContent,
  TapGestureRecognizer,
  Text,
  TextInput,
  useColorScheme,
  useSafeAreaInsets,
  View,
} from "nitro-ui-renderer";
import {
  SnippetStore,
  type KudzuSnippet,
  type SyncStatusInfo,
} from "app-snippetstore";
import exploreIcon from "./assets/icons/explore.svg";
import homeIcon from "./assets/icons/home.svg";

const Tab = createBottomTabNavigator();
const SnippetsStack = createStackNavigator();
const buttonBackground = isLiquidGlassSupported
  ? undefined
  : "rgba(120, 120, 128, 0.16)";

const store = new SnippetStore();

type SnippetsStackParamList = {
  SnippetList: undefined;
  SnippetEditor: { snippetId?: string };
};

function newSnippetId() {
  return "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx".replace(/[xy]/g, (char) => {
    const n = (Math.random() * 16) | 0;
    const value = char === "x" ? n : (n & 0x3) | 0x8;
    return value.toString(16);
  });
}

function isoNow() {
  return new Date().toISOString().replace(/\.\d{3}Z$/, "Z");
}

function useThemeColors() {
  const colorScheme = useColorScheme();
  const dark = colorScheme === "dark";
  return {
    dark,
    text: dark ? ("white" as const) : ("black" as const),
    secondary: 0x666666ff,
    card: dark ? 0x1c1c1eff : 0xf2f2f7ff,
    border: dark ? 0x3a3a3cff : 0xd1d1d6ff,
    danger: 0xff3b30ff,
    accent: 0x007affff,
  };
}

function GlassButton({
  label,
  onPress,
  tint,
}: {
  label: string;
  onPress: () => void;
  tint?: number;
}) {
  const colors = useThemeColors();
  const gestures = useMemo(() => {
    const gesture = new TapGestureRecognizer();
    gesture.onTap = onPress;
    return [gesture];
  }, [onPress]);

  return (
    <LiquidGlassView
      interactive
      style={{ cornerRadius: 14, background: buttonBackground }}
      layout={{
        paddingVertical: 12,
        paddingHorizontal: 16,
        alignItems: "center",
      }}
      gestureRecognizers={gestures}
    >
      <Text color={tint ?? colors.text} fontWeight="semibold">
        {label}
      </Text>
    </LiquidGlassView>
  );
}

function SnippetListScreen() {
  const colors = useThemeColors();
  const insets = useSafeAreaInsets();
  const navigation =
    useNavigation<StackNavigationProp<SnippetsStackParamList, "SnippetList">>();
  const [snippets, setSnippets] = useState<KudzuSnippet[]>([]);

  const reload = () => {
    setSnippets(store.listSnippets());
  };

  useEffect(() => {
    let cancelled = false;
    const boot = async () => {
      try {
        store.ensureSeeded();
        await store.syncNow();
      } catch (error) {
        console.error(error);
      }
      if (!cancelled) {
        reload();
      }
    };
    void boot();
    return () => {
      cancelled = true;
    };
  }, []);

  useEffect(() => {
    const unsubscribe = navigation.addListener("focus", () => {
      reload();
      void store.syncNow().then(() => reload()).catch(console.error);
    });
    return unsubscribe;
  }, [navigation]);

  const openNew = useMemo(() => {
    const gesture = new TapGestureRecognizer();
    gesture.onTap = () => navigation.navigate("SnippetEditor", {});
    return [gesture];
  }, [navigation]);

  return (
    <View layout={{ flex: 1 }}>
      <ScrollView
        layout={{ flex: 1 }}
        contentInsetAdjustmentBehavior="automatic"
      >
        <ScrollViewContent>
          <View
            layout={{
              padding: 16,
              gap: 12,
              paddingBottom: insets.bottom + 24,
              paddingTop: insets.top + 16,
              paddingRight: insets.right + 16,
              paddingLeft: insets.left + 16,
            }}
          >
            <View
              layout={{
                flexDirection: "row",
                justifyContent: "space-between",
                alignItems: "center",
              }}
            >
              <Text fontSize={28} fontWeight="bold" color={colors.text}>
                Snippets
              </Text>
              <LiquidGlassView
                interactive
                style={{ cornerRadius: 16, background: buttonBackground }}
                layout={{ paddingVertical: 8, paddingHorizontal: 14 }}
                gestureRecognizers={openNew}
              >
                <Text color={colors.accent} fontWeight="semibold">
                  Add
                </Text>
              </LiquidGlassView>
            </View>

            <Text color={colors.secondary}>
              Shared with the Kudzu keyboard. Type a trigger, tap a header chip,
              or search in Snippets mode.
            </Text>

            {snippets.length === 0 ? (
              <View
                style={{ background: colors.card, cornerRadius: 16 }}
                layout={{ padding: 16 }}
              >
                <Text color={colors.secondary}>
                  No snippets yet. Tap Add to create one.
                </Text>
              </View>
            ) : (
              snippets.map((snippet) => {
                const open = () =>
                  navigation.navigate("SnippetEditor", {
                    snippetId: snippet.id,
                  });
                const gesture = new TapGestureRecognizer();
                gesture.onTap = open;
                const triggers = snippet.triggers.join(", ");
                const preview = snippet.content.replace(/\n/g, " ");
                return (
                  <View
                    key={snippet.id}
                    style={{ background: colors.card, cornerRadius: 16 }}
                    layout={{ padding: 14, gap: 4 }}
                    gestureRecognizers={[gesture]}
                  >
                    <View
                      layout={{
                        flexDirection: "row",
                        justifyContent: "space-between",
                        gap: 8,
                      }}
                    >
                      <Text
                        fontWeight="semibold"
                        color={colors.text}
                        numberOfLines={1}
                      >
                        {snippet.name || triggers || "Untitled"}
                      </Text>
                      <Text
                        color={
                          snippet.isEnabled ? colors.accent : colors.secondary
                        }
                        fontSize={13}
                      >
                        {snippet.isEnabled ? "On" : "Off"}
                      </Text>
                    </View>
                    <Text color={colors.secondary} numberOfLines={1}>
                      {triggers || "No trigger"}
                      {snippet.pinToToolbar ? " · Header" : ""}
                    </Text>
                    <Text color={colors.secondary} numberOfLines={2}>
                      {preview}
                    </Text>
                  </View>
                );
              })
            )}
          </View>
        </ScrollViewContent>
      </ScrollView>
    </View>
  );
}

function SnippetEditorScreen() {
  const colors = useThemeColors();
  const insets = useSafeAreaInsets();
  const navigation =
    useNavigation<
      StackNavigationProp<SnippetsStackParamList, "SnippetEditor">
    >();
  const route = useRoute();
  const snippetId = (
    route.params as SnippetsStackParamList["SnippetEditor"] | undefined
  )?.snippetId;

  const existing = snippetId
    ? store.listSnippets().find((snippet) => snippet.id === snippetId)
    : undefined;

  const [name, setName] = useState(existing?.name ?? "");
  const [triggersText, setTriggersText] = useState(
    existing?.triggers.join(", ") ?? ";",
  );
  const [content, setContent] = useState(existing?.content ?? "");
  const [isEnabled, setIsEnabled] = useState(existing?.isEnabled ?? true);
  const [pinToToolbar, setPinToToolbar] = useState(
    existing?.pinToToolbar ?? false,
  );
  const [error, setError] = useState<string | null>(null);

  const parseTriggers = (value: string) =>
    value
      .split(/[,|\n]/)
      .map((part) => part.trim())
      .filter(Boolean);

  const save = () => {
    const triggers = parseTriggers(triggersText);
    if (triggers.length === 0) {
      setError("Add at least one trigger, e.g. ;sig");
      return;
    }
    if (!content.trim()) {
      setError("Expansion content cannot be empty");
      return;
    }
    const now = isoNow();
    const next: KudzuSnippet = {
      id: existing?.id ?? newSnippetId(),
      name: name.trim() || triggers[0]!,
      triggers,
      content,
      isEnabled,
      pinToToolbar,
      createdAt: existing?.createdAt || now,
      updatedAt: now,
    };
    const snippets = store
      .listSnippets()
      .filter((snippet) => snippet.id !== next.id);
    store.saveSnippets([next, ...snippets]);
    navigation.goBack();
  };

  const remove = () => {
    if (!existing) {
      navigation.goBack();
      return;
    }
    store.saveSnippets(
      store.listSnippets().filter((snippet) => snippet.id !== existing.id),
    );
    navigation.goBack();
  };

  return (
    <ScrollView layout={{ flex: 1 }} contentInsetAdjustmentBehavior="automatic">
      <ScrollViewContent>
        <View
          layout={{
            gap: 14,
            paddingBottom: insets.bottom + 32,
            paddingTop: insets.top + 16,
            paddingRight: insets.right + 16,
            paddingLeft: insets.left + 16,
          }}
        >
          <Field label="Name" colors={colors}>
            <TextInput
              defaultValue={name}
              placeholder="Signature"
              onTextChanged={(change) => setName(change.text)}
              layout={{ flexGrow: 1, minHeight: 44 }}
            />
          </Field>

          <Field
            label="Triggers"
            colors={colors}
            hint="Comma-separated, e.g. ;sig, ;signature"
          >
            <TextInput
              defaultValue={triggersText}
              placeholder=";sig"
              onTextChanged={(change) => setTriggersText(change.text)}
              layout={{ flexGrow: 1, minHeight: 44 }}
            />
          </Field>

          <Field label="Expansion" colors={colors}>
            <TextInput
              multiline
              defaultValue={content}
              placeholder="Best regards,"
              onTextChanged={(change) => setContent(change.text)}
              layout={{ flexGrow: 1, minHeight: 140 }}
            />
          </Field>

          <GlassButton
            label={isEnabled ? "Enabled" : "Disabled"}
            onPress={() => setIsEnabled((value) => !value)}
            tint={isEnabled ? colors.accent : colors.secondary}
          />

          <GlassButton
            label={
              pinToToolbar ? "On keyboard header" : "Not on keyboard header"
            }
            onPress={() => setPinToToolbar((value) => !value)}
            tint={pinToToolbar ? colors.accent : colors.secondary}
          />
          <Text color={colors.secondary} fontSize={13}>
            Pinned snippets appear as one-tap expansion chips above the keys.
          </Text>

          {error ? <Text color={colors.danger}>{error}</Text> : null}

          <GlassButton
            label="Save snippet"
            onPress={save}
            tint={colors.accent}
          />
          {existing ? (
            <GlassButton label="Delete" onPress={remove} tint={colors.danger} />
          ) : null}
        </View>
      </ScrollViewContent>
    </ScrollView>
  );
}

function Field({
  label,
  hint,
  colors,
  children,
}: {
  label: string;
  hint?: string;
  colors: ReturnType<typeof useThemeColors>;
  children: ReactNode;
}) {
  return (
    <View layout={{ gap: 6 }}>
      <Text fontWeight="semibold" color={colors.text}>
        {label}
      </Text>
      {hint ? (
        <Text color={colors.secondary} fontSize={13}>
          {hint}
        </Text>
      ) : null}
      <View
        style={{
          background: colors.card,
          cornerRadius: 14,
          borderColor: colors.border,
        }}
        layout={{ paddingHorizontal: 12, paddingVertical: 4 }}
      >
        {children}
      </View>
    </View>
  );
}

function SnippetsStackScreen() {
  return (
    <SnippetsStack.Navigator>
      <SnippetsStack.Screen
        name="SnippetList"
        component={SnippetListScreen}
        options={{ title: "Snippets", headerShown: false }}
      />
      <SnippetsStack.Screen
        name="SnippetEditor"
        component={SnippetEditorScreen}
        options={{ title: "Edit snippet" }}
      />
    </SnippetsStack.Navigator>
  );
}

function syncTint(
  state: string,
  colors: ReturnType<typeof useThemeColors>,
): number {
  switch (state) {
    case "upToDate":
      return colors.accent;
    case "syncing":
      return colors.secondary;
    case "error":
    case "unavailable":
    case "needsUpdate":
      return colors.danger;
    case "noAccount":
      return 0xff9500ff;
    default:
      return colors.secondary;
  }
}

function SetupScreen() {
  const colors = useThemeColors();
  const insets = useSafeAreaInsets();
  const [sync, setSync] = useState<SyncStatusInfo>(() => store.getSyncStatus());
  const [syncing, setSyncing] = useState(false);

  const refreshSync = () => {
    setSync(store.getSyncStatus());
  };

  const runSync = async () => {
    setSyncing(true);
    try {
      const next = await store.syncNow();
      setSync(next);
    } catch (error) {
      console.error(error);
      refreshSync();
    } finally {
      setSyncing(false);
    }
  };

  useEffect(() => {
    void runSync();
  }, []);

  const openSettings = () => {
    Linking.openURL("app-settings:").catch(console.error);
  };

  return (
    <ScrollView layout={{ flex: 1 }} contentInsetAdjustmentBehavior="automatic">
      <ScrollViewContent>
        <View
          layout={{
            padding: insets.top + 16,
            paddingBottom: insets.bottom + 24,
            gap: 16,
            paddingRight: insets.right + 16,
            paddingLeft: insets.left + 16,
          }}
        >
          <Text fontSize={28} fontWeight="bold" color={colors.text}>
            Setup
          </Text>
          <Text color={colors.secondary}>
            Kudzu’s custom keyboard expands typed triggers and can open a
            searchable snippet list. Snippets sync with Mac Kudzu over iCloud.
          </Text>

          <View
            style={{ background: colors.card, cornerRadius: 16 }}
            layout={{ padding: 16, gap: 8 }}
          >
            <Text fontWeight="semibold" color={colors.text}>
              iCloud sync
            </Text>
            <Text color={syncTint(sync.state, colors)}>
              {syncing ? "Syncing…" : sync.message}
            </Text>
            {sync.lastSyncAt ? (
              <Text color={colors.secondary} fontSize={13}>
                Last sync {sync.lastSyncAt}
              </Text>
            ) : null}
            <GlassButton
              label={syncing ? "Syncing…" : "Sync now"}
              onPress={() => {
                if (!syncing) {
                  void runSync();
                }
              }}
              tint={colors.accent}
            />
          </View>

          <View
            style={{ background: colors.card, cornerRadius: 16 }}
            layout={{ padding: 16, gap: 10 }}
          >
            <Text fontWeight="semibold" color={colors.text}>
              1. Enable the keyboard
            </Text>
            <Text color={colors.secondary}>
              Settings → General → Keyboard → Keyboards → Add New Keyboard →
              Kudzu.
            </Text>
            <Text fontWeight="semibold" color={colors.text}>
              2. Allow Full Access
            </Text>
            <Text color={colors.secondary}>
              Turn on Allow Full Access for Kudzu so the keyboard can read
              snippets from the app.
            </Text>
            <Text fontWeight="semibold" color={colors.text}>
              3. Use it
            </Text>
            <Text color={colors.secondary}>
              In any text field, long-press the globe key and choose Kudzu. Type
              a trigger like ;sig, tap a header chip, or open Snippets to search
              and insert. Pin chips from a snippet’s editor.
            </Text>
          </View>

          <GlassButton
            label="Open Settings"
            onPress={openSettings}
            tint={colors.accent}
          />
        </View>
      </ScrollViewContent>
    </ScrollView>
  );
}

export function App() {
  useEffect(() => {
    let cancelled = false;
    const boot = async () => {
      try {
        store.ensureSeeded();
        await store.syncNow();
      } catch (error) {
        console.error(error);
      }
      if (cancelled) {
        return;
      }
    };
    void boot();
    return () => {
      cancelled = true;
    };
  }, []);

  return (
    <NavigationContainer>
      <Tab.Navigator>
        <Tab.Screen
          name="Snippets"
          component={SnippetsStackScreen}
          options={{
            tabBarIcon: Platform.select({
              ios: { sfSymbol: "text.badge.plus" },
              android: homeIcon,
            }),
          }}
        />
        <Tab.Screen
          name="Setup"
          component={SetupScreen}
          options={{
            tabBarIcon: Platform.select({
              ios: { sfSymbol: "keyboard" },
              android: exploreIcon,
            }),
          }}
        />
      </Tab.Navigator>
    </NavigationContainer>
  );
}
