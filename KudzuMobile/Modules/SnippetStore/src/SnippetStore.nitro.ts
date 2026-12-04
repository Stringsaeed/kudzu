import { Android, iOS, type HybridObject } from 'nitro-core'

export * from '#nitro/SnippetStore'

/** One local snippet shared with the keyboard via App Groups. */
export interface KudzuSnippet {
  id: string
  name: string
  triggers: string[]
  content: string
  isEnabled: boolean
  /** When true, show a one-tap expansion chip in the keyboard header. */
  pinToToolbar: boolean
  createdAt: string
  updatedAt: string
}

/** Host CloudKit sync status (keyboard never talks to CloudKit). */
export interface SyncStatusInfo {
  /** idle | syncing | upToDate | error | noAccount | unavailable | needsUpdate */
  state: string
  message: string
  /** ISO-8601 timestamp, or empty when never synced. */
  lastSyncAt: string
}

@iOS({ language: 'swift', implementation: { className: 'HybridSnippetStore' } })
@Android({ language: 'kotlin', implementation: { className: 'HybridSnippetStore' } })
export declare class SnippetStore extends HybridObject {
  public constructor()
  /** Reads snippets from the App Group library file. */
  listSnippets(): KudzuSnippet[]
  /** Replaces the library file with the given snippets. */
  saveSnippets(snippets: KudzuSnippet[]): void
  /** Migrates ids / writes demo snippets when the library file is missing. */
  ensureSeeded(): void
  /** Current CloudKit sync status (host). */
  getSyncStatus(): SyncStatusInfo
  /** Pull then push against desktop's iCloud container/zone; refreshes App Group. */
  syncNow(): Promise<SyncStatusInfo>
}
