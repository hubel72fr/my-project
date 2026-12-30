import SwiftUI
import ActivityKit
import AudioToolbox
import Combine

private struct Lesson {
    let art: SceneArt
    let title: String
    let action: String
    let reason: String

    init(_ art: SceneArt, _ title: String, _ action: String, _ reason: String) {
        self.art = art
        self.title = title
        self.action = action
        self.reason = reason
    }

    static func steps(_ r: Recipe, _ gear: [Equipment]) -> [Lesson] {
        [
            Lesson(.heat, "Chauffe l’eau à \(r.temperature) °C", "Prévois \(r.water) g et environ 180 g de plus pour le rinçage. Respecte la capacité de ta bouilloire.", "Le préchauffage limite les pertes de chaleur pendant l’extraction."),
            Lesson(.weigh, "Pèse \(r.dose) g de grains", "Pose un récipient sur la balance, fais la tare et ajoute les grains.", "À dose constante, tu peux comparer plus facilement deux moutures."),
            Lesson(.adjust, "Règle le moulin", "\(gear[0].name) · \(r.clicks) clics. Depuis le zéro, sans forcer, desserre de \(r.turns) sur le K6.", "Un tour du K6 correspond à 60 clics. Pour un autre moulin, utilise ton équivalence."),
            Lesson(.grind, "Mouds le café", "Verse les \(r.dose) g dans le moulin. Garde-le droit et tourne régulièrement jusqu’à ce qu’il n’y ait plus de résistance.", "Moudre juste avant de verser préserve les arômes volatils."),
            Lesson(.fold, "Replie la couture", "Sur le filtre à plat, rabats la bande gaufrée sur un côté, de la pointe au bord.", "Le pli permet au papier d’épouser le cône sans faire de bosse."),
            Lesson(.insert, "Installe le filtre", "Pose le porte-filtre sur la carafe. Ouvre le papier et centre la pointe dans l’orifice.", "Un filtre bien ajusté réduit les plis et les poches d’air."),
            Lesson(.rinse, "Rince tout le papier", "Verse de l’eau chaude sur tout le pourtour intérieur, puis descends en spirale jusqu’au fond.", "Le rinçage plaque le filtre et chauffe la carafe."),
            Lesson(.empty, "Vide la carafe", "Laisse égoutter. Pose le cône sur un support stable, jette l’eau chaude, puis replace le cône.", "Cette eau diluerait ta tasse."),
            Lesson(.fill, "Ajoute la mouture", "Verse les \(r.dose) g au centre du filtre humide.", "Évite de laisser du café sec sur les côtés."),
            Lesson(.level, "Égalise le lit", "Secoue légèrement le cône de gauche à droite, sans tasser.", "L’eau peut alors traverser le café de façon plus régulière."),
            Lesson(.place, "Pose le tout sur la balance", "Centre la carafe, le cône et le café sur le plateau sec.", "Aucun élément ne doit toucher le plan de travail."),
            Lesson(.tare, "Fais la tare", "Appuie sur la tare et attends 0 g. Ne remets plus à zéro entre les versements.", "Chaque cible correspond au poids total d’eau versée."),
            Lesson(.bloom, "Prêt à verser", "Lance le chrono au premier filet. Vise \(r.steps.first?.weight ?? 0) g, du centre vers les bords, sans toucher le papier.", "La pré-infusion humidifie les particules et laisse le gaz s’échapper.")
        ]
    }
}

struct Guide: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var index = 0
    @State private var start = Date()
    @State private var why = false
    var body: some View {
        if store.session != nil { TimerView() }
        else {
            let lessons = Lesson.steps(store.selected, store.book.equipment)
            let step = lessons[index]
            let last = index == lessons.count - 1
            VStack(spacing: 16) {
                HStack {
                    Button("Quitter") { store.guide = false }
                    Spacer()
                    Text("\(index+1) / \(lessons.count)").monospacedDigit()
                    Spacer()
                    Button("Passer") { index = lessons.count - 1 }.disabled(last)
                }
                ProgressView(value: Double(index+1), total: Double(lessons.count))
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Illustration(scene: step.art, anchor: start).frame(height: 236)
                        Text(store.selected.name).captionStyle()
                        Text(step.title).editorial().accessibilityAddTraits(.isHeader)
                        Text(step.action).font(.title3).lineSpacing(4)
                        DisclosureGroup("Pourquoi ce geste ?", isExpanded: $why) {
                            Text(step.reason).foregroundStyle(.secondary).padding(.top, 6)
                        }
                        if last { Plan(recipe: store.selected) }
                    }.transition(.opacity)
                }
                .id(index)
                HStack(spacing: 16) {
                    Button { index -= 1 } label: { Image(systemName: "arrow.left").frame(width: 48, height: 48) }
                        .disabled(index == 0).accessibilityLabel("Étape précédente")
                    Button(last ? "Lancer le chrono" : "Continuer") {
                        if last { store.session = Session(recipe: store.selected, bagID: store.coffee) }
                        else { index += 1 }
                    }.buttonStyle(Primary())
                }
            }.padding(22).background(Color.parchment.ignoresSafeArea())
            .animation(reduced ? nil : .easeInOut(duration: 0.22), value: index)
            .onChange(of: index) { _, _ in why = false; start = .now }
            .sensoryFeedback(.selection, trigger: index) { _, _ in store.book.haptics }
        }
    }
}

struct TimerView: View {
    @Environment(Store.self) private var store
    @Environment(\.scenePhase) private var lifecycle
    @State private var now = Date()
    @State private var previous = -1
    @State private var cancel = false
    @State private var live: Activity<BrewActivity>?
    @State private var oldIdle = false
    @ScaledMetric(relativeTo: .largeTitle) private var dialSize: CGFloat = 88
    private let pulse = Timer.publish(every: 0.15, on: .main, in: .common).autoconnect()

    var body: some View {
        if let session = store.session {
            let r = session.recipe
            let t = session.elapsed(now)
            let phase = Phase(r,t)
            let paused = session.pause != nil
            VStack(spacing: 12) {
                HStack {
                    Button("Quitter") { cancel = true }
                    Spacer()
                    Text(r.name).font(.subheadline.weight(.medium))
                    Spacer()
                    Button { store.book.sound.toggle() } label: {
                        Image(systemName: store.book.sound ? "speaker.wave.2" : "speaker.slash")
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel(store.book.sound ? "Couper le son" : "Activer le son")
                }
                ProgressView(value: min(Double(t)/Double(r.latest),1))
                ScrollView {
                    VStack(spacing: 12) {
                        Text(paused ? "En pause" : phase.stage).captionStyle()
                        Text(clock(t)).font(.system(size: dialSize, weight: .medium, design: .rounded))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.48)
                            .accessibilityLabel("\(t/60) minutes et \(t%60) secondes")
                        Text("Fin prévue · " + r.duration).font(.subheadline).foregroundStyle(.secondary)
                        Illustration(scene: art(phase.motion), anchor: session.origin.addingTimeInterval(Double(phase.start)),
                                     frozen: session.pause).frame(height: 158)
                        Text(paused ? "Chrono arrêté" : phase.instruction).editorial()
                        Text("Cible · \(phase.target) g").font(.largeTitle.bold()).foregroundStyle(Color.pine)
                        Text(tip(phase.motion)).font(.callout).foregroundStyle(.secondary)
                        Divider().padding(.vertical, 3)
                        Text(phase.next + (phase.remaining > 0 ? " dans " + clock(phase.remaining) : ""))
                            .font(.headline).monospacedDigit()
                    }.frame(maxWidth: .infinity).multilineTextAlignment(.center)
                }
                HStack {
                    correction(-5)
                    Button(paused ? "Reprendre" : "Pause") { change { $0.toggle($1) } }.buttonStyle(Primary())
                    correction(5)
                }
                Button("Terminer et noter") { endLive(); store.finish() }.frame(minHeight: 44)
            }.padding(.horizontal, 20).background(Color.parchment.ignoresSafeArea())
            .onAppear {
                oldIdle = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
                tick(session, force: true)
            }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = oldIdle }
            .onReceive(pulse) { _ in if lifecycle == .active { tick(session) } }
            .onChange(of: lifecycle) { _, state in
                if state == .active { tick(session, force: true) }
            }
            .confirmationDialog("Abandonner l’extraction ?", isPresented: $cancel, titleVisibility: .visible) {
                Button("Abandonner", role: .destructive) {
                    endLive()
                    store.session = nil
                    store.guide = false
                }
                Button("Continuer", role: .cancel) {}
            }
        }
    }

    private func art(_ motion: Phase.Motion) -> SceneArt {
        switch motion {
        case .bloom: .bloom
        case .pour: .pour
        case .swirl: .swirl
        case .soak: .soak
        case .drain: .drain
        }
    }

    private func tip(_ motion: Phase.Motion) -> String {
        switch motion {
        case .bloom, .pour: "En cercles, sans toucher le papier. Fie-toi à la balance."
        case .swirl: "Déplace doucement le cône en cercle, sans verser."
        case .soak, .drain: "Une fois la cible atteinte, ne verse plus."
        }
    }

    private func correction(_ delta: Int) -> some View {
        Button(delta < 0 ? "− 5 s" : "+ 5 s") { change { $0.correct(delta, at: $1) } }
            .frame(minWidth: 62, minHeight: 50)
    }

    private func change(_ update: (inout Session, Date) -> Void) {
        guard var session = store.session else { return }
        update(&session, .now)
        store.session = session
        tick(session, force: true)
    }

    private func tick(_ session: Session, force: Bool = false) {
        let instant = Date()
        let t = session.elapsed(instant)
        guard force || t != previous else { return }
        now = instant
        let r = session.recipe
        let phase = Phase(r,t)
        let boundary = t == 0 || (t > 0 && Phase(r,t-1).motion != phase.motion)
            || phase.start == t || t == r.finish || t == r.latest
        let warn = store.book.warning && (1...3).contains(phase.remaining)
        if session.pause == nil && (boundary || warn) && previous != t {
            if store.book.sound { AudioServicesPlaySystemSound(boundary ? 1057 : 1104) }
            if store.book.haptics { UIImpactFeedbackGenerator(style: boundary ? .medium : .soft).impactOccurred() }
        }
        if boundary && session.pause == nil && UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: phase.instruction + ". Cible : " + String(phase.target) + " grammes.")
        }
        let missed = t > previous + 1
        previous = t
        guard (force || boundary || missed), !store.demonstration, store.book.live, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let until = session.origin.addingTimeInterval(Double(phase.boundary))
        let state = BrewActivity.ContentState(origin: session.origin, paused: session.pause == nil ? nil : t,
                                              action: phase.instruction, target: phase.target, until: until)
        let content = ActivityContent(state: state, staleDate: session.pause == nil ? until : nil)
        if let existing = live ?? Activity<BrewActivity>.activities.first(where: { $0.attributes.sessionID == session.id }) {
            live = existing
            Task { await existing.update(content) }
        } else {
            live = try? Activity.request(attributes: BrewActivity(recipe: r.name, sessionID: session.id),
                                         content: content, pushType: nil)
        }
    }

    private func endLive() {
        if let live { Task { await live.end(nil, dismissalPolicy: .immediate) } }
    }
}
