import {
  createContext,
  useContext,
  useState,
  useCallback,
  useEffect,
  useMemo,
  type ReactNode,
} from "react";
import vi from "./locales/vi.json";
import en from "./locales/en.json";
import ru from "./locales/ru.json";

export type Locale = "vi" | "en" | "ru";

const STORAGE_KEY = "hexforge_locale";

const DICT: Record<Locale, Record<string, string>> = {
  vi,
  en,
  ru,
};

function isLocale(value: unknown): value is Locale {
  return value === "vi" || value === "en" || value === "ru";
}

/**
 * Augment or item name in the UI language. The local database only has English and Vietnamese,
 * so the Russian name comes from the downloaded game data.
 */
export function gameName(
  locale: Locale,
  names: { name_en?: string | null; name_vi?: string | null },
  ruName?: string
): string {
  const { name_en: enName, name_vi: viName } = names;
  if (locale === "vi") return viName || enName || "";
  return (locale === "ru" && ruName) || enName || viName || "";
}

type TranslateVars = Record<string, string | number>;

function interpolate(text: string, vars?: TranslateVars): string {
  if (!vars) return text;
  let out = text;
  for (const [k, v] of Object.entries(vars)) {
    out = out.split(`{${k}}`).join(String(v));
  }
  return out;
}

interface I18nContextValue {
  locale: Locale;
  setLocale: (next: Locale) => void;
  t: (key: string, vars?: TranslateVars) => string;
  /** Inline pair for text not in the locale JSON: Vietnamese, English, Russian. */
  tx: (vi: string, en: string, ru: string) => string;
}

const I18nContext = createContext<I18nContextValue>({
  locale: "en",
  setLocale: () => {},
  t: (k, vars) => interpolate(DICT.en[k] ?? k, vars),
  tx: (_vi, en) => en,
});

/**
 * Dictionary lookup for non-React helpers. Reads the persisted/system locale at call time, so call
 * it during render of a component that uses `useI18n()` and include `locale` in `useMemo` deps.
 */
export function tNow(key: string, vars?: TranslateVars): string {
  const loc = resolveLocale();
  return interpolate(DICT[loc][key] ?? DICT.en[key] ?? key, vars);
}

/**
 * `tx` for non-React helpers. Reads the persisted/system locale at call time, so call it
 * during render of a component that uses `useI18n()` (it re-renders on a language change)
 * and include `locale` in any useMemo deps that capture its result.
 */
export function txNow(vi: string, en: string, ru: string): string {
  return { vi, en, ru }[resolveLocale()];
}

/** Vietnamese or Russian when the OS/WebView prefers it, otherwise English. */
export function detectSystemLocale(): Locale {
  try {
    const prefs =
      navigator.languages?.length ? navigator.languages : [navigator.language];
    for (const tag of prefs) {
      const base = tag?.toLowerCase().split(/[-_]/)[0];
      if (isLocale(base)) return base;
    }
  } catch {
    // ignore
  }
  return "en";
}

/** The user's saved choice wins; with none saved, follow the system language. */
export function resolveLocale(): Locale {
  try {
    const saved = localStorage.getItem(STORAGE_KEY);
    if (isLocale(saved)) return saved;
  } catch {
    // ignore
  }
  return detectSystemLocale();
}

export function I18nProvider({ children }: { children: ReactNode }) {
  const [locale, setLocaleState] = useState<Locale>(resolveLocale);

  const setLocale = useCallback((next: Locale) => {
    setLocaleState(next);
    try {
      localStorage.setItem(STORAGE_KEY, next);
    } catch {
      // ignore
    }
  }, []);

  // Keep Dashboard and Overlay WebViews in sync when language changes in either window
  useEffect(() => {
    const onStorage = (e: StorageEvent) => {
      if (e.key === STORAGE_KEY && isLocale(e.newValue)) {
        setLocaleState(e.newValue);
      }
    };
    window.addEventListener("storage", onStorage);
    return () => window.removeEventListener("storage", onStorage);
  }, []);

  useEffect(() => {
    document.documentElement.lang = locale;
  }, [locale]);

  const t = useCallback(
    (key: string, vars?: TranslateVars) =>
      interpolate(DICT[locale][key] ?? DICT.en[key] ?? key, vars),
    [locale]
  );

  const tx = useCallback(
    (viText: string, enText: string, ruText: string) =>
      ({ vi: viText, en: enText, ru: ruText })[locale],
    [locale]
  );

  const value = useMemo(
    () => ({ locale, setLocale, t, tx }),
    [locale, setLocale, t, tx]
  );

  return (
    <I18nContext.Provider value={value}>
      {children}
    </I18nContext.Provider>
  );
}

export function useI18n() {
  return useContext(I18nContext);
}
