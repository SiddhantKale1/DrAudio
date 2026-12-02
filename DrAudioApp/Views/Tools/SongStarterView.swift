import SwiftUI

struct SongStarterView: View {
    @State private var genre: LocalGenerators.SongStarterGenre = .trap
    @State private var key: MusicalKey = .c
    @State private var moodPrompt: String = ""
    @State private var previewProject: StudioProject? = nil

    let onOpenInStudio: (StudioProject) -> Void

    var body: some View {
        ZStack {
            DrAudioTheme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Local SongStarter")
                        .font(.title2.bold())
                        .foregroundColor(DrAudioTheme.textPrimary)
                    Text("Generates an editable 4-track chord progression, bassline, lead melody, and drum groove completely offline.")
                        .font(.subheadline)
                        .foregroundColor(DrAudioTheme.textSecondary)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Genre").font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                        Picker("Genre", selection: $genre) {
                            ForEach(LocalGenerators.SongStarterGenre.allCases) { g in
                                Text(g.rawValue).tag(g)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Key").font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                        Picker("Key", selection: $key) {
                            ForEach(MusicalKey.allCases) { k in
                                Text(k.rawValue).tag(k)
                            }
                        }
                        .pickerStyle(.menu)
                        .padding(10)
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    TextField("Mood or vibe (e.g. dark midnight, bright upbeat)", text: $moodPrompt)
                        .padding(12)
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(DrAudioTheme.border))

                    Button {
                        previewProject = LocalGenerators.generateStarterProject(genre: genre, key: key, moodPrompt: moodPrompt)
                    } label: {
                        Label("Generate 4-Track Idea", systemImage: "sparkles")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(DrAudioTheme.indigo)
                            .foregroundColor(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if let generated = previewProject {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(generated.title)
                                .font(.headline)
                                .foregroundColor(DrAudioTheme.playGreen)
                            Text("\(Int(generated.bpm)) BPM • \(generated.key.rawValue) \(generated.scale.rawValue) • \(generated.tracks.count) Tracks")
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(DrAudioTheme.textSecondary)
                            ForEach(generated.tracks) { tr in
                                HStack {
                                    Circle().fill(Color(hex: tr.colorHex)).frame(width: 8, height: 8)
                                    Text(tr.name).foregroundColor(DrAudioTheme.textPrimary)
                                    Spacer()
                                    Text(tr.type.rawValue).font(.caption).foregroundColor(DrAudioTheme.textSecondary)
                                }
                            }
                            Button("Open in Studio") {
                                onOpenInStudio(generated)
                            }
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .background(DrAudioTheme.playGreen)
                            .foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .padding()
                        .background(DrAudioTheme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                .padding()
            }
        }
        .navigationTitle("SongStarter")
    }
}
