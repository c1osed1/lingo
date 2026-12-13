import SwiftUI

struct TranslationSettingsSheet: View {
    @ObservedObject private var settings = TranslationSettings.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Режим") {
                    ForEach(TranslationMode.allCases) { mode in
                        Button {
                            settings.mode = mode
                        } label: {
                            HStack {
                                Text(mode.title)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if settings.mode == mode {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section("Если текст на китайском") {
                    ForEach(ChineseTarget.allCases) { target in
                        Button {
                            settings.chineseTarget = target
                        } label: {
                            HStack {
                                Text(target.title)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if settings.chineseTarget == target {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                Section {
                    Text("EN ↔ RU — классика. → 中文 — английский/русский в китайский. Для китайских треков выбери 中文 → Русский или English.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Перевод")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
    }
}
