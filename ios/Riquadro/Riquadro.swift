// Riquadro con una nota sulla schermata Home dell'iPhone (iOS 17 e successivi).
// Copyright (C) 2026 Pietro De Filippis (TecnikGeek) — AGPL-3.0-or-later, vedi COPYING
import AppIntents
import SwiftUI
import WidgetKit

struct NotaScelta: AppEntity {
  let id: Int
  let titolo: String
  static let typeDisplayRepresentation: TypeDisplayRepresentation = "Nota"
  static let defaultQuery = CercaNote()
  var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(titolo)") }
}

struct CercaNote: EntityQuery {
  func entities(for ids: [Int]) async throws -> [NotaScelta] {
    NoteCondivise.leggi().filter { ids.contains($0.id) }.map { NotaScelta(id: $0.id, titolo: $0.titolo) }
  }

  func suggestedEntities() async throws -> [NotaScelta] {
    NoteCondivise.leggi().map { NotaScelta(id: $0.id, titolo: $0.titolo) }
  }
}

struct ScegliNota: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Scegli una nota"
  static let description = IntentDescription("La nota da mostrare")
  @Parameter(title: "Nota") var nota: NotaScelta?
}

struct Voce: TimelineEntry {
  let date: Date
  let nota: NotaCondivisa?
}

struct Fornitore: AppIntentTimelineProvider {
  private func voce(_ s: ScegliNota) -> Voce {
    let note = NoteCondivise.leggi()
    // senza scelta: la nota più recente
    return Voce(date: .now, nota: s.nota == nil ? note.first : note.first { $0.id == s.nota!.id })
  }

  func placeholder(in context: Context) -> Voce { Voce(date: .now, nota: nil) }
  func snapshot(for s: ScegliNota, in context: Context) async -> Voce { voce(s) }
  func timeline(for s: ScegliNota, in context: Context) async -> Timeline<Voce> {
    Timeline(entries: [voce(s)], policy: .never)
  }
}

private func colore(_ v: Int) -> Color {
  Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

struct VistaNota: View {
  let nota: NotaCondivisa?

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      RoundedRectangle(cornerRadius: 2).fill(colore(nota?.striscia ?? 0xEAB308)).frame(height: 4)
      Text(nota?.titolo ?? "tk-note").font(.system(size: 14, weight: .heavy)).foregroundStyle(colore(0x0F172A)).lineLimit(1)
      Text(nota?.testo ?? "Tocca per aprire tk-note").font(.system(size: 12)).foregroundStyle(colore(0x1E293B))
      Spacer(minLength: 0)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .containerBackground(colore(nota?.fondo ?? 0xFEF9C3), for: .widget)
    .widgetURL(nota.flatMap { URL(string: "tk-note://nota/\($0.id)") })
  }
}

@main
struct RiquadroNota: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "RiquadroNota", intent: ScegliNota.self, provider: Fornitore()) { v in
      VistaNota(nota: v.nota)
    }
    .configurationDisplayName("Nota")
    .description("Una nota sulla schermata Home.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}
