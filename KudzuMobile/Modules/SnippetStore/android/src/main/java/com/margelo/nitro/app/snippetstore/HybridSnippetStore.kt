package com.margelo.nitro.app.snippetstore

import android.content.Context
import com.margelo.nitro.core.Promise
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID

class HybridSnippetStore : HybridSnippetStoreSpec() {
  override fun listSnippets(): Array<KudzuSnippet> {
    val file = libraryFile()
    if (!file.exists()) {
      return emptyArray()
    }
    val root = JSONObject(file.readText())
    val snippets = root.optJSONArray("snippets") ?: JSONArray()
    return Array(snippets.length()) { index ->
      val item = snippets.getJSONObject(index)
      val triggersJson = item.optJSONArray("triggers") ?: JSONArray()
      val triggers = Array(triggersJson.length()) { triggerIndex ->
        triggersJson.getString(triggerIndex)
      }
      KudzuSnippet(
        item.getString("id"),
        item.optString("name"),
        triggers,
        item.optString("content"),
        item.optBoolean("isEnabled", true),
        item.optBoolean("pinToToolbar", false),
        item.optString("createdAt", isoNow()),
        item.optString("updatedAt", isoNow()),
      )
    }
  }

  override fun saveSnippets(snippets: Array<KudzuSnippet>) {
    val now = isoNow()
    val array = JSONArray()
    for (snippet in snippets) {
      val triggers = JSONArray()
      for (trigger in snippet.triggers) {
        triggers.put(trigger)
      }
      val created = snippet.createdAt.ifEmpty { now }
      val updated = snippet.updatedAt.ifEmpty { now }
      array.put(
        JSONObject()
          .put("id", snippet.id)
          .put("name", snippet.name)
          .put("triggers", triggers)
          .put("content", snippet.content)
          .put("isEnabled", snippet.isEnabled)
          .put("pinToToolbar", snippet.pinToToolbar)
          .put("createdAt", created)
          .put("updatedAt", updated),
      )
    }
    val root = JSONObject()
      .put("version", 1)
      .put("snippets", array)
    libraryFile().writeText(root.toString(2))
  }

  override fun ensureSeeded() {
    val file = libraryFile()
    if (file.exists()) {
      // Migrate legacy non-UUID seed ids in place.
      val current = listSnippets()
      var changed = false
      val migrated = current.map { snippet ->
        if (isUuid(snippet.id)) {
          snippet
        } else {
          changed = true
          KudzuSnippet(
            UUID.randomUUID().toString().lowercase(),
            snippet.name,
            snippet.triggers,
            snippet.content,
            snippet.isEnabled,
            snippet.pinToToolbar,
            snippet.createdAt.ifEmpty { isoNow() },
            isoNow(),
          )
        }
      }.toTypedArray()
      if (changed) {
        saveSnippets(migrated)
      }
      return
    }
    val now = isoNow()
    fun seed(name: String, triggers: Array<String>, content: String, pin: Boolean) =
      KudzuSnippet(
        UUID.randomUUID().toString().lowercase(),
        name,
        triggers,
        content,
        true,
        pin,
        now,
        now,
      )
    saveSnippets(
      arrayOf(
        seed("Signature", arrayOf(";sig"), "Best regards,\nSaeed", true),
        seed("Be right back", arrayOf(";brb"), "Be right back!", true),
        seed("Home address", arrayOf(";addr"), "123 Kudzu Lane\nSan Francisco, CA", false),
        seed("Email", arrayOf(";em"), "hello@kudzu.site", false),
      ),
    )
  }

  override fun getSyncStatus(): SyncStatusInfo {
    return SyncStatusInfo(
      "unavailable",
      "iCloud sync is iOS-only in this build.",
      "",
    )
  }

  override fun syncNow(): Promise<SyncStatusInfo> {
    return Promise.resolved(
      SyncStatusInfo(
        "unavailable",
        "iCloud sync is iOS-only in this build.",
        "",
      ),
    )
  }

  private fun libraryFile(): File {
    val context = appContext()
    val dir = File(context.filesDir, "kudzu")
    if (!dir.exists()) {
      dir.mkdirs()
    }
    return File(dir, "snippets.json")
  }

  private fun appContext(): Context {
    val activityThread = Class.forName("android.app.ActivityThread")
    val current = activityThread.getMethod("currentApplication").invoke(null)
    return current as Context
  }

  private fun isoNow(): String {
    val format = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
    format.timeZone = TimeZone.getTimeZone("UTC")
    return format.format(Date())
  }

  private fun isUuid(value: String): Boolean {
    return try {
      UUID.fromString(value)
      true
    } catch (_: IllegalArgumentException) {
      false
    }
  }

  companion object : HybridSnippetStoreSpec.Companion {
    override fun constructor() = HybridSnippetStore()
  }
}
