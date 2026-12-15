"use client"

import { useRef, useState } from "react"
import { toast } from "sonner"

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
import { Input } from "@/components/ui/input"
import { api } from "@/lib/backend"
import { useStore } from "@/lib/store"
import type { FormProfile, ProfileSection } from "@/lib/types"
import { cn } from "@/lib/utils"

import { Segmented } from "../segmented"

const COMMON: { title: string; fields: { token: string; label: string }[] }[] = [
  {
    title: "Contact",
    fields: [
      { token: "email", label: "Email" },
      { token: "tel", label: "Phone" },
      { token: "given-name", label: "First name" },
      { token: "family-name", label: "Last name" },
      { token: "name", label: "Full name" },
      { token: "organization", label: "Company" },
    ],
  },
  {
    title: "Address",
    fields: [
      { token: "address-line1", label: "Address" },
      { token: "address-line2", label: "Apartment" },
      { token: "address-level2", label: "City" },
      { token: "address-level1", label: "State or governorate" },
      { token: "postal-code", label: "Postal code" },
      { token: "country", label: "Country" },
    ],
  },
]

const MORE: { token: string; label: string }[] = [
  { token: "honorific-prefix", label: "Honorific" },
  { token: "additional-name", label: "Middle name" },
  { token: "honorific-suffix", label: "Suffix" },
  { token: "nickname", label: "Nickname" },
  { token: "organization-title", label: "Job title" },
  { token: "username", label: "Username" },
  { token: "url", label: "Website" },
  { token: "address-line3", label: "Address line 3" },
  { token: "bday", label: "Birthday" },
  { token: "language", label: "Language" },
]

function blank(name: string, section?: ProfileSection): FormProfile {
  const now = new Date().toISOString().replace(/\.\d{3}Z$/, "Z")
  return { id: crypto.randomUUID(), name, section, fields: {}, custom: [], createdAt: now, updatedAt: now }
}

/** Settings page for the profiles the browser extension fills from. */
export function FormProfiles() {
  const profiles = useStore((s) => s.library.profiles ?? [])
  const saveProfiles = useStore((s) => s.saveFormProfiles)
  const [selectedId, setSelectedId] = useState<string | null>(null)
  const [draft, setDraft] = useState<FormProfile | null>(null)
  const draftRef = useRef<FormProfile | null>(null)
  const saving = useRef(Promise.resolve())
  const [confirmDelete, setConfirmDelete] = useState(false)

  const activeId = selectedId ?? profiles[0]?.id ?? null
  const saved = profiles.find((profile) => profile.id === activeId) ?? null
  const shown = draft && draft.id === activeId ? draft : saved

  function remember(profile: FormProfile | null) {
    draftRef.current = profile
    setDraft(profile)
  }

  function persist(profile: FormProfile) {
    const run = saving.current.then(async () => {
      const latest = useStore.getState().library.profiles ?? []
      const next = latest.some((item) => item.id === profile.id)
        ? latest.map((item) => (item.id === profile.id ? profile : item))
        : [...latest, profile]
      return saveProfiles(next)
    })
    saving.current = run.then(
      () => undefined,
      () => undefined,
    )
    return run
  }

  async function commit(profile: FormProfile) {
    try {
      await persist(profile)
    } catch (error) {
      toast.error("Could not save that profile", { description: String(error) })
    }
  }

  async function choose(id: string) {
    if ((draftRef.current?.id ?? activeId) === id) return
    const current = draftRef.current
    if (current) await commit(current)
    setSelectedId(id)
    remember(null)
  }

  async function addOne() {
    const current = draftRef.current
    if (current) await commit(current)
    const profile = blank(profiles.length === 0 && !current ? "Personal" : "New profile")
    remember(profile)
    setSelectedId(profile.id)
    await commit(profile)
  }

  async function addStarters() {
    const starters = [blank("Personal"), blank("Work"), blank("Shipping", "shipping")]
    remember(starters[0])
    setSelectedId(starters[0].id)
    const run = saving.current.then(() => saveProfiles([...(useStore.getState().library.profiles ?? []), ...starters]))
    saving.current = run.then(
      () => undefined,
      () => undefined,
    )
    try {
      await run
    } catch (error) {
      toast.error("Could not add profiles", { description: String(error) })
    }
  }

  async function onExport() {
    try {
      const current = draftRef.current
      if (current) await persist(current)
      const json = await api.exportFormProfiles()
      const blob = new Blob([json], { type: "application/json" })
      const url = URL.createObjectURL(blob)
      const link = document.createElement("a")
      link.href = url
      link.download = "kudzu-form-profiles.json"
      link.click()
      URL.revokeObjectURL(url)
    } catch (error) {
      toast.error("Could not export profiles", { description: String(error) })
    }
  }

  function patch(profile: FormProfile) {
    remember(profile)
  }

  return (
    <>
      <section className="flex flex-col gap-2" aria-label="Form profiles">
        <div className="px-1">
          <h2 className="text-[13px] font-semibold">Form profiles</h2>
          <p className="text-xs text-muted-foreground">
            Values the browser extension can match to a form, by label or autocomplete hint. They stay in your library and sync with your snippets.
          </p>
        </div>
        <div className="flex flex-col gap-3 rounded-xl bg-surface px-4 py-3 shadow-card">
          <p className="text-xs text-muted-foreground">
            This version exports a file the extension imports. It does not update on its own. A direct link from the app is the next step. Password and card fields are never filled.
          </p>
          <div className="flex flex-wrap items-center gap-2">
            {profiles.map((profile) => {
              const active = shown?.id === profile.id
              return (
                <button
                  key={profile.id}
                  type="button"
                  aria-pressed={active}
                  onClick={() => void choose(profile.id)}
                  className={cn(
                    "h-7 rounded-lg px-2.5 text-[13px] press",
                    active ? "bg-surface-raised text-foreground shadow-raised" : "text-muted-foreground hover:bg-accent hover:text-foreground",
                  )}
                >
                  {(active ? shown?.name : profile.name) || "Untitled"}
                </button>
              )
            })}
            <Button size="sm" variant="secondary" onClick={() => void addOne()}>
              New profile
            </Button>
            <Button size="sm" variant="secondary" onClick={() => void onExport()} disabled={profiles.length === 0 && !shown}>
              Export for the extension
            </Button>
          </div>
        </div>
      </section>

      {!shown && (
        <section className="flex flex-col gap-3 rounded-xl bg-surface px-4 py-4 shadow-card" aria-label="No form profiles">
          <p className="text-[13px]">No profiles yet.</p>
          <p className="text-xs text-muted-foreground">Add Personal, Work, and Shipping, or start with one and name it yourself.</p>
          <div className="flex flex-wrap gap-2">
            <Button size="sm" onClick={() => void addStarters()}>
              Add Personal, Work, and Shipping
            </Button>
            <Button size="sm" variant="secondary" onClick={() => void addOne()}>
              New profile
            </Button>
          </div>
        </section>
      )}

      {shown && (
        <div
          onBlur={(event) => {
            const next = event.relatedTarget
            if (next instanceof Node && event.currentTarget.contains(next)) return
            const current = draftRef.current
            if (current) void commit(current)
          }}
        >
          <ProfileEditor profile={shown} onChange={patch} onDelete={() => setConfirmDelete(true)} />
        </div>
      )}

      <AlertDialog open={confirmDelete} onOpenChange={setConfirmDelete}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>Delete {shown?.name || "this profile"}?</AlertDialogTitle>
            <AlertDialogDescription>The extension keeps a copy until you import a new export.</AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel>Cancel</AlertDialogCancel>
            <AlertDialogAction
              variant="destructive"
              onClick={() => {
                if (!shown) return
                const id = shown.id
                const latest = useStore.getState().library.profiles ?? []
                const next = latest.filter((profile) => profile.id !== id)
                remember(null)
                setSelectedId(next[0]?.id ?? null)
                const run = saving.current.then(() => saveProfiles(next))
                saving.current = run.then(
                  () => undefined,
                  () => undefined,
                )
                void run.catch((error: unknown) => toast.error("Could not delete that profile", { description: String(error) }))
              }}
            >
              Delete
            </AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </>
  )
}

function ProfileEditor({
  profile,
  onChange,
  onDelete,
}: {
  profile: FormProfile
  onChange: (profile: FormProfile) => void
  onDelete: () => void
}) {
  const section = profile.section ?? "any"
  const fields = profile.fields ?? {}
  const custom = profile.custom ?? []

  function setToken(token: string, value: string) {
    const next = { ...fields }
    if (value.trim()) next[token] = value
    else delete next[token]
    onChange({ ...profile, fields: next })
  }

  return (
    <div className="flex flex-col gap-8">
      <section className="flex flex-col gap-3 rounded-xl bg-surface px-4 py-4 shadow-card" aria-label="Profile details">
        <label className="flex flex-col gap-1.5">
          <span className="text-[13px] font-medium">Name</span>
          <Input
            aria-label="Profile name"
            value={profile.name}
            onChange={(event) => onChange({ ...profile, name: event.target.value })}
          />
        </label>
        <div className="flex flex-col gap-1.5">
          <span className="text-[13px] font-medium">Section</span>
          <Segmented
            label="Profile section"
            value={section}
            onChange={(value) => onChange({ ...profile, section: value })}
            options={[
              { value: "any", label: "Any" },
              { value: "shipping", label: "Shipping" },
              { value: "billing", label: "Billing" },
            ]}
          />
          <p className="text-xs text-muted-foreground">
            Shipping fills shipping fields and fields with no section. It leaves billing fields alone. Any fills every match.
          </p>
        </div>
      </section>

      {COMMON.map((group) => (
        <section key={group.title} className="flex flex-col gap-2" aria-label={group.title}>
          <h3 className="px-1 text-[13px] font-semibold">{group.title}</h3>
          <div className="grid gap-3 rounded-xl bg-surface px-4 py-4 shadow-card sm:grid-cols-2">
            {group.fields.map((field) => (
              <label key={field.token} className="flex flex-col gap-1.5">
                <span className="text-xs text-muted-foreground">{field.label}</span>
                <Input
                  aria-label={field.label}
                  autoComplete={field.token}
                  value={fields[field.token] ?? ""}
                  onChange={(event) => setToken(field.token, event.target.value)}
                />
              </label>
            ))}
          </div>
        </section>
      ))}

      <details className="rounded-xl bg-surface px-4 py-3 shadow-card">
        <summary className="cursor-pointer text-[13px] font-medium">More fields</summary>
        <div className="mt-3 grid gap-3 sm:grid-cols-2">
          {MORE.map((field) => (
            <label key={field.token} className="flex flex-col gap-1.5">
              <span className="text-xs text-muted-foreground">{field.label}</span>
              <Input
                aria-label={field.label}
                autoComplete={field.token}
                value={fields[field.token] ?? ""}
                onChange={(event) => setToken(field.token, event.target.value)}
              />
            </label>
          ))}
        </div>
      </details>

      <section className="flex flex-col gap-2" aria-label="Custom fields">
        <div className="px-1">
          <h3 className="text-[13px] font-semibold">Custom fields</h3>
          <p className="text-xs text-muted-foreground">Matched by the label you type here, when no standard field fits.</p>
        </div>
        <div className="flex flex-col gap-3 rounded-xl bg-surface px-4 py-4 shadow-card">
          {custom.map((field, index) => (
            <div key={`${profile.id}-${index}`} className="grid grid-cols-[1fr_1fr_auto] items-end gap-2">
              <label className="flex flex-col gap-1.5">
                <span className="text-xs text-muted-foreground">Label</span>
                <Input
                  aria-label={`Custom field ${index + 1} label`}
                  value={field.name}
                  onChange={(event) => {
                    const next = custom.map((item, itemIndex) => (itemIndex === index ? { ...item, name: event.target.value } : item))
                    onChange({ ...profile, custom: next })
                  }}
                />
              </label>
              <label className="flex flex-col gap-1.5">
                <span className="text-xs text-muted-foreground">Value</span>
                <Input
                  aria-label={`Custom field ${index + 1} value`}
                  value={field.value}
                  onChange={(event) => {
                    const next = custom.map((item, itemIndex) => (itemIndex === index ? { ...item, value: event.target.value } : item))
                    onChange({ ...profile, custom: next })
                  }}
                />
              </label>
              <Button
                size="sm"
                variant="ghost"
                onClick={() => onChange({ ...profile, custom: custom.filter((_, itemIndex) => itemIndex !== index) })}
              >
                Remove
              </Button>
            </div>
          ))}
          <Button size="sm" variant="secondary" className="self-start" onClick={() => onChange({ ...profile, custom: [...custom, { name: "", value: "" }] })}>
            Add custom field
          </Button>
        </div>
      </section>

      <div>
        <Button size="sm" variant="destructive" onClick={onDelete}>
          Delete profile
        </Button>
      </div>
    </div>
  )
}
