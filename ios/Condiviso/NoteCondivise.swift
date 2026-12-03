// Note per il riquadro: l'app le scrive nel portachiavi condiviso con la sua estensione, che le legge.
// Copyright (C) 2026 Pietro De Filippis (TecnikGeek) — AGPL-3.0-or-later, vedi COPYING
import Foundation
import Security

struct NotaCondivisa: Codable {
  let id: Int
  let titolo: String
  let testo: String
  let fondo: Int
  let striscia: Int
}

enum NoteCondivise {
  private static func ricerca() -> [String: Any] {
    var q: [String: Any] = [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "tk-note-riquadri",
      kSecAttrAccount as String: "note",
    ]
    if let g = Bundle.main.object(forInfoDictionaryKey: "TkPortachiavi") as? String {
      q[kSecAttrAccessGroup as String] = g
    }
    return q
  }

  static func scrivi(_ dati: Data) {
    let cambia: [String: Any] = [
      kSecValueData as String: dati,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    if SecItemUpdate(ricerca() as CFDictionary, cambia as CFDictionary) == errSecItemNotFound {
      SecItemAdd(ricerca().merging(cambia) { a, _ in a } as CFDictionary, nil)
    }
  }

  static func leggi() -> [NotaCondivisa] {
    var q = ricerca()
    q[kSecReturnData as String] = true
    var r: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return [] }
    return (try? JSONDecoder().decode([NotaCondivisa].self, from: d)) ?? []
  }
}
