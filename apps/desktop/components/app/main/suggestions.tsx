"use client"

import { useState } from "react"
import { toast } from "sonner"

import { Badge } from "@/components/ui/badge"
import { Button } from "@/components/ui/button"
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from "@/components/ui/alert-dialog"
import { Switch } from "@/components/ui/switch"
import { useStore } from "@/lib/store"
import type { PhraseSuggestion } from "@/lib/types"
import { cn } from "@/lib/utils"

function PhraseLine({ phrase, quiet }: { phrase: PhraseSuggestion; quiet?: boolean }) {
  const accept = useStore((s) => s.acceptSuggestion)
  const dismiss = useStore((s) => s.dismissSuggestion)
  const never = useStore((s) => s.neverSuggestion)
  const run = (action: () => Promise<void>, failure: string) => {
    void action().catch((error: unknown) => toast.error(failure, { description: String(error) }))
  }
  return (
    <div className={cn("flex flex-col gap-2", !quiet && "min-w-0")}>
      <p className={cn("text-[13px] text-foreground", quiet ? "line-clamp-3" : "line-clamp-2")}>{phrase.text}</p>
      <p className="text-xs text-muted-foreground">
        Typed {phrase.count} times. Suggested trigger <span className="font-mono text-foreground">{phrase.trigger}</span>
      </p>
      <div className="flex flex-wrap gap-1.5">
        <Button size="sm" onClick={() => run(() => accept(phrase.id), "Could not create the snippet")}>
          Create snippet
        </Button>
        <Button size="sm" variant="secondary" onClick={() => run(() => dismiss(phrase.id), "Could not dismiss that suggestion")}>
          Not now
        </Button>
        <Button size="sm" variant="ghost" onClick={() => run(() => never(phrase.id), "Could not hide that suggestion")}>
          Never
        </Button>
      </div>
    </div>
  )
}

/** A single floating card. Hidden unless suggestions are on and a phrase is ready. */
export function SuggestionCard() {
  const available = useStore((s) => s.suggestionsAvailable)
  const enabled = useStore((s) => s.settings.snippetSuggestions)
  const inSettings = useStore((s) => s.view.kind === "settings")
  const phrase = useStore((s) => (s.suggestionState?.enabled ? s.suggestionState.phrases[0] : undefined))
  const extra = useStore((s) => Math.max(0, (s.suggestionState?.phrases.length ?? 0) - 1))
  // Settings already lists every phrase. The card is for the library, so it does not cover that page.
  if (!available || !enabled || !phrase || inSettings) return null
  return (
    <section
      aria-label="Snippet suggestion"
      className="fixed bottom-4 right-4 z-40 w-[min(380px,calc(100%-2rem))] rounded-xl bg-surface p-3 shadow-raised"
    >
      <p className="mb-1 text-xs font-medium text-muted-foreground">You type this often</p>
      <PhraseLine phrase={phrase} quiet />
      {extra > 0 && (
        <p className="mt-2 text-xs text-muted-foreground">{extra === 1 ? "1 more under Settings, Expansion." : `${extra} more under Settings, Expansion.`}</p>
      )}
    </section>
  )
}

/** Settings block. Rendered only when this build includes the feature. */
export function SuggestionSettings() {
  const available = useStore((s) => s.suggestionsAvailable)
  const settings = useStore((s) => s.settings)
  const state = useStore((s) => s.suggestionState)
  const update = useStore((s) => s.updateSettings)
  const wipe = useStore((s) => s.wipeSuggestions)
  const [confirm, setConfirm] = useState(false)
  if (!available) return null
  const phrases = state?.phrases ?? []
  const counts = state?.countEntries ?? 0
  const hasData = phrases.length > 0 || counts > 0 || (state?.suppressed ?? 0) > 0
  return (
    <section className="flex flex-col gap-2" aria-label="Snippet suggestions">
      <div className="px-1">
        <h2 className="flex items-center gap-2 text-[13px] font-semibold">
          Suggestions
          <Badge variant="secondary">Experimental</Badge>
        </h2>
        <p className="text-xs text-muted-foreground">
          When you type the same phrase a few times, Kudzu can offer to save it. Everything stays on this Mac. Nothing is sent anywhere.
        </p>
      </div>
      <div className="divide-y divide-hairline rounded-xl bg-surface px-4 shadow-card">
        <div className="flex min-h-14 items-center gap-6 py-3">
          <div className="min-w-0 flex-1">
            <label htmlFor="suggest-snippets" className="text-[13px] font-medium">
              Suggest snippets
            </label>
            <p className="text-xs text-muted-foreground">Experimental, and off until you turn it on. Expansion stays as it is today while this is off.</p>
          </div>
          <Switch
            id="suggest-snippets"
            checked={settings.snippetSuggestions}
            onCheckedChange={(snippetSuggestions) => void update({ snippetSuggestions })}
          />
        </div>
        <div className="flex flex-col gap-3 py-3">
          <p className="text-xs text-muted-foreground">
            {phrases.length === 0 && counts === 0
              ? "No phrases saved yet. A phrase is kept only after you type it a few times, and it is deleted after 14 days."
              : phrases.length === 0
                ? `${counts} repeat counter${counts === 1 ? "" : "s"} on this Mac, with no phrase text saved yet. Kept for 14 days.`
                : `${phrases.length} phrase${phrases.length === 1 ? "" : "s"} ready. ${counts} repeat counter${counts === 1 ? "" : "s"} on this Mac. Counters do not include the text until a phrase repeats. Kept for 14 days.`}
          </p>
          {phrases.map((phrase) => (
            <div key={phrase.id} className="rounded-lg bg-surface-raised px-3 py-2 shadow-raised">
              <PhraseLine phrase={phrase} />
            </div>
          ))}
          <div>
            <Button size="sm" variant="secondary" disabled={!hasData} onClick={() => setConfirm(true)}>
              Erase collected data
            </Button>
          </div>
        </div>
      </div>
      <AlertDialog open={confirm} onOpenChange={setConfirm}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>Erase suggestion data?</AlertDialogTitle>
            <AlertDialogDescription>
              This deletes saved phrases, repeat counts, and never-suggest choices from this Mac. Snippets you already created stay.
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Cancel</AlertDialogCancel>
            <AlertDialogAction
              onClick={() => {
                void wipe().then(
                  () => toast.success("Suggestion data erased"),
                  (error: unknown) => toast.error("Could not erase suggestion data", { description: String(error) }),
                )
              }}
            >
              Erase
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </section>
  )
}
