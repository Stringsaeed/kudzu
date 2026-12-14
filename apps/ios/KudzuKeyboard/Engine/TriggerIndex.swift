import Foundation

/// Longest enabled trigger that is a suffix of the buffer.
/// Candidates are grouped by their last character so a keystroke does not
/// scan the whole library.
struct TriggerIndex {
  struct Candidate {
    var trigger: String
    var snippet: Int
  }

  private var byLast: [Character: [Candidate]] = [:]
  private var snippets: [KeyboardSnippet] = []
  private(set) var maxLength = 0

  init(snippets: [KeyboardSnippet] = []) {
    self.snippets = snippets
    var grouped: [Character: [Candidate]] = [:]
    for (index, snippet) in snippets.enumerated() {
      for trigger in snippet.triggers where !trigger.isEmpty {
        guard let last = trigger.last else { continue }
        grouped[last, default: []].append(Candidate(trigger: trigger, snippet: index))
        if trigger.count > maxLength { maxLength = trigger.count }
      }
    }
    for key in grouped.keys {
      grouped[key]?.sort { lhs, rhs in
        if lhs.trigger.count != rhs.trigger.count {
          return lhs.trigger.count > rhs.trigger.count
        }
        return lhs.snippet < rhs.snippet
      }
    }
    byLast = grouped
  }

  func match(buffer: String) -> (snippet: KeyboardSnippet, trigger: String)? {
    guard let last = buffer.last, let candidates = byLast[last] else { return nil }
    for candidate in candidates where buffer.hasSuffix(candidate.trigger) {
      return (snippets[candidate.snippet], candidate.trigger)
    }
    return nil
  }
}
