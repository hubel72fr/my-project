import SwiftUI
import ActivityKit
import AudioToolbox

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
        let ground = gear[0].mode == .ground
        let first = r.pour(at: 0)
        let route = first?.route.rawValue ?? "Spirale"
        let grind = ground ? "le café moulu" : "les grains"
        return [
            Lesson(.heat, "Chauffe l’eau à \(r.temperature) °C", "Prévois \(r.water) g pour le café et environ 180 g de plus pour rincer le filtre. Jette l’eau de rinçage. Respecte la capacité de ta bouilloire.", "Le préchauffage limite les pertes de chaleur pendant l’extraction."),
            Lesson(.weigh, "Pèse \(r.dose) g de café", "Pose un récipient sur la balance, fais la tare et ajoute \(grind).", "À dose constante, tu peux comparer plus facilement deux moutures."),
            Lesson(.adjust, "Règle le moulin", "\(gear[0].name) · \(r.grindLabel)", gear[0].mode == .k6 ? "Depuis le zéro, sans forcer, desserre de \(r.turns)." : "Note ton réglage pour reproduire cette tasse. Les graduations varient selon le moulin."),
            Lesson(.grind, "Mouds le café", "Mouds les \(r.dose) g de café avec ton moulin selon ses instructions.", "Moudre juste avant de verser préserve les arômes volatils."),
            Lesson(.fold, "Prépare le filtre", "Si le papier a une couture, replie-la pour qu’il épouse le porte-filtre.", "Un filtre bien ajusté réduit les plis."),
            Lesson(.insert, "Installe le filtre", "Place le porte-filtre sur la carafe et centre le filtre à l’intérieur.", "Vérifie que l’ensemble est stable avant de verser."),
            Lesson(.rinse, "Rince tout le papier", "Verse de l’eau chaude sur tout le pourtour intérieur, puis descends en spirale jusqu’au fond.", "Le rinçage plaque le filtre et chauffe la carafe."),
            Lesson(.empty, "Vide la carafe", "Laisse égoutter. Pose le porte-filtre sur un support stable, jette l’eau chaude, puis replace le porte-filtre.", "Cette eau diluerait ta tasse."),
            Lesson(.fill, "Ajoute la mouture", "Verse les \(r.dose) g au centre du filtre humide.", "Évite de laisser du café sec sur les côtés."),
            Lesson(.level, "Égalise le lit", "Secoue légèrement le porte-filtre de gauche à droite, sans tasser.", "L’eau peut alors traverser le café de façon plus régulière."),
            Lesson(.place, "Pose le tout sur la balance", "Centre la carafe, le porte-filtre et le café sur le plateau sec.", "Aucun élément ne doit toucher le plan de travail."),
            Lesson(.tare, "Fais la tare", "Appuie sur le bouton tare de ta balance pour afficher 0 g. Ne remets plus à zéro entre les versements.", "Chaque cible correspond au poids total d’eau versée."),
            Lesson(.bloom, "Prêt à verser", "Vérifie que la balance indique 0 g. Lance le chrono au premier filet et vise \(first?.total ?? 0) g. \(route), sans toucher le papier. Ne refais plus la tare.", "La pré-infusion humidifie les particules et laisse le gaz s’échapper.")
        ].filter { !ground || ($0.art != .adjust && $0.art != .grind) }
    }
}

struct Guide: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var index = 0
    @State private var start = Date()
    @State private var why = false
    @State private var started = false

    var body: some View {
        content
            .alert("Carnet", isPresented: Binding(
                get: { store.error != nil },
                set: { if !$0 { store.error = nil } }
            )) {
                Button("Fermer") {}
            } message: { Text(store.error ?? "") }
    }

    @ViewBuilder private var content: some View {
        if store.session != nil { TimerView() }
        else {
            let lessons = Lesson.steps(store.selected, store.book.equipment)
            let position = min(max(0, index), lessons.count - 1)
            let step = lessons[position]
            let last = position == lessons.count - 1
            VStack(spacing: 16) {
                HStack {
                    Button("Quitter") { store.guide = false }.frame(minHeight: 44)
                    Spacer()
                    Text("\(position+1) / \(lessons.count)").monospacedDigit()
                    Spacer()
                    Button("Aller au chrono") { index = lessons.count - 1 }
                        .frame(minHeight: 44).disabled(last)
                }
                ProgressView(value: Double(position+1), total: Double(lessons.count))
                    .animation(reduced ? nil : .easeOut(duration: 0.18), value: index)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Illustration(scene: step.art, anchor: start)
                            .frame(height: last ? 144 : 202)
                            .background { Circle().fill(Color.clay.opacity(0.10)) }
                        Text(store.selected.name).captionStyle()
                        if let slot = [SceneArt.heat: 1, .weigh: 4, .insert: 2, .empty: 3, .tare: 4][step.art],
                           store.book.equipment[slot].name != Equipment.defaults[slot].name {
                            Text(store.book.equipment[slot].name).font(.balance(.subheadline)).foregroundStyle(Color.pine)
                        }
                        Text(step.title).editorial().foregroundStyle(Color.pine).accessibilityAddTraits(.isHeader)
                        Text(step.action).font(.balance(.title3)).lineSpacing(4)
                        DisclosureGroup("Pourquoi ce geste ?", isExpanded: $why) {
                            Text(step.reason).foregroundStyle(.secondary).padding(.top, 6)
                        }
                        if last { Plan(recipe: store.selected) }
                    }.padding(16).background(Color.panel, in: RoundedRectangle(cornerRadius: 24))
                }
                .id(index)
                .transition(.identity)
                HStack(spacing: 16) {
                    Button { index = max(0, position - 1) } label: { Image(systemName: "arrow.left").frame(width: 48, height: 48) }
                        .disabled(position == 0).accessibilityLabel("Étape précédente")
                    Button(last ? "Lancer le chrono" : "Continuer") {
                        guard store.session == nil, position == index else { return }
                        if last {
                            guard store.selected.valid else {
                                store.error = "Recette incomplète. Quitte le guide et vérifie les versements."
                                return
                            }
                            store.session = Session(recipe: store.selected, bagID: store.coffee)
                        } else { index = position + 1 }
                    }.buttonStyle(Primary())
                }
            }.padding(22).background(Color.parchment.ignoresSafeArea())
            .onAppear {
                guard !started else { return }
                started = true
                if store.book.quickStart == true {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { index = lessons.count - 1 }
                }
            }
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
    @State private var confirmFinish = false
    @State private var oldIdle = false
    @State private var details = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.dynamicTypeSize) private var typeSize

    private struct TickSchedule: Equatable {
        let sessionID: UUID
        let origin: Date
        let pause: Date?
        let active: Bool
    }

    var body: some View {
        if let session = store.session {
            let r = session.recipe
            let t = session.elapsed(now)
            let phase = Phase(r,t)
            let paused = session.pause != nil
            VStack(spacing: 8) {
                HStack(spacing: 4) {
                    Button { cancel = true } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.accessibilityLabel("Quitter")
                    if !typeSize.isAccessibilitySize { Color.clear.frame(width: 44, height: 1).accessibilityHidden(true) }
                    Spacer(minLength: 0)
                    Text(clock(t)).font(.custom("GeistMono-Light", size: 25, relativeTo: .title2))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                        .contentTransition(reduced ? .identity : .numericText(value: Double(t)))
                        .animation(reduced ? nil : .easeOut(duration: 0.16), value: t)
                        .accessibilityLabel("\(t/60) minutes et \(t%60) secondes")
                    Spacer(minLength: 0)
                    Button { details = true } label: {
                        Image(systemName: "info.circle").frame(width: 44, height: 44)
                    }.accessibilityLabel("Conseils pour ce geste")
                    Button { store.book.sound.toggle() } label: {
                        Image(systemName: store.book.sound ? "speaker.wave.2" : "speaker.slash")
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel(store.book.sound ? "Couper le son" : "Activer le son")
                }.font(.balance(.title3))
                ProgressView(value: min(Double(t) / Double(max(1, r.latest)), 1))
                    .accessibilityLabel("Progression de la préparation")
                    .animation(reduced || paused ? nil : .linear(duration: 0.25), value: t)
                GeometryReader { proxy in
                    ScrollView {
                        PhaseDisplay(session: session, phase: phase, height: proxy.size.height)
                            .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                            .multilineTextAlignment(.center)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .id(phase.stage)
                    .transition(.opacity)
                }
                .animation(reduced ? nil : .easeOut(duration: 0.18), value: phase.stage)
                .sheet(isPresented: $details) {
                    NavigationStack {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                Text(phase.stage).captionStyle()
                                if let pour = phase.pour, phase.isPouring {
                                    Text("\(clock(pour.start)) – \(clock(pour.end)) · \(pour.seconds) s").font(.balance(.headline))
                                    Text("\(pour.route.rawValue) · ≈ \(pour.height) cm au-dessus de l’eau · agitation \(pour.agitation). Évite le bord pointillé.")
                                    Text("Arrête au poids indiqué, même avant le signal. Le débit est une cible à comparer avec ta balance.")
                                    Text(pour.lesson)
                                } else if phase.motion == .swirl {
                                    Text(r.swirlTip(at: phase.start))
                                } else {
                                    Text("Ne verse plus et ne refais pas la tare. L’eau continue de traverser le café.")
                                }
                                Text("Fin prévue · \(r.duration)").font(.balance(.subheadline))
                                if !paused { Text("Le chrono continue.").foregroundStyle(Color.clay) }
                            }.padding(22)
                        }.paper().navigationTitle(r.name).navigationBarTitleDisplayMode(.inline)
                        .toolbar { Button("Fermer") { details = false } }
                    }
                    .presentationDetents([.medium, .large])
                }
                .onChange(of: phase.boundary) { details = false }
                HStack {
                    correction(-5)
                    Button(paused ? "Reprendre" : "Pause") { change { $0.toggle($1) } }.buttonStyle(Primary())
                    correction(5)
                }
                Button("Terminer et noter") {
                    if session.elapsed(.now) < (r.steps.last?.time ?? 0) {
                        confirmFinish = true
                    } else { finish() }
                }
                .frame(minHeight: 44)
                .confirmationDialog("Terminer avant le dernier geste ?", isPresented: $confirmFinish, titleVisibility: .visible) {
                    Button("Confirmer la fin") { finish() }
                    Button("Continuer", role: .cancel) {}
                } message: {
                    if session.bagID == nil {
                        Text("Cette tasse sera enregistrée dans le journal.")
                    } else {
                        Text("Cette tasse sera enregistrée et la dose de café sera déduite du sachet.")
                    }
                }
            }.padding(.horizontal, 20).background(Color.parchment.ignoresSafeArea())
            .onAppear {
                oldIdle = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
            }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = oldIdle }
            .task(id: TickSchedule(sessionID: session.id, origin: session.origin, pause: session.pause, active: lifecycle == .active)) {
                guard lifecycle == .active else { return }
                tick(session, force: true)
                guard session.pause == nil else { return }
                // Wake at the next elapsed second. Recompute from the origin after
                // interruptions instead of replaying missed ticks or queuing cues.
                while !Task.isCancelled {
                    let elapsed = Date.now.timeIntervalSince(session.origin)
                    let delay = 1 - (elapsed - floor(elapsed))
                    do { try await Task.sleep(for: .seconds(delay), tolerance: .milliseconds(15)) }
                    catch { return }
                    guard !Task.isCancelled, store.session?.id == session.id else { return }
                    tick(session)
                }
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

    private func finish() {
        guard store.session != nil else { return }
        if store.finish() { endLive() }
    }

    private func correction(_ delta: Int) -> some View {
        Button {
            change { $0.correct(delta, at: $1) }
        } label: {
            Text(delta < 0 ? "− 5 s" : "+ 5 s")
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(minWidth: 62, minHeight: 50).contentShape(Rectangle())
        }
        .accessibilityHint(delta < 0 ? "Recule le chrono de cinq secondes" : "Avance le chrono de cinq secondes")
    }

    private func change(_ update: (inout Session, Date) -> Void) {
        guard var session = store.session else { return }
        let instant = Date.now
        update(&session, instant)
        now = instant
        store.session = session
    }

    private func tick(_ session: Session, force: Bool = false) {
        let instant = Date()
        let t = session.elapsed(instant)
        guard force || t != previous else { return }
        now = instant
        let r = session.recipe
        let phase = Phase(r,t)
        let missed = t > previous + 1
        let boundary = t == 0 || phase.start == t || t == r.finish || t == r.latest
            || phase.gestureEnd == t
        let warn = store.book.warning && (1...3).contains(phase.remaining)
        if session.pause == nil && (boundary || warn) && previous != t {
            if store.book.sound { AudioServicesPlaySystemSound(boundary ? 1057 : 1104) }
            if store.book.haptics { UIImpactFeedbackGenerator(style: boundary ? .medium : .soft).impactOccurred() }
        }
        if (boundary || missed || force) && session.pause == nil && UIAccessibility.isVoiceOverRunning {
            var message = phase.instruction + ". Total visé sur la balance, \(phase.target) grammes."
            if let pour = phase.pour, phase.isPouring {
                message += " Débit cible, \(pour.flow). \(pour.route.rawValue), à environ \(pour.height) centimètres."
            }
            if phase.motion == .swirl { message = phase.stage + ". " + phase.instruction }
            UIAccessibility.post(notification: .announcement, argument: message)
        }
        previous = t
        guard (force || boundary || missed), !store.demonstration, store.book.live, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let until = session.origin.addingTimeInterval(Double(phase.boundary))
        let state = BrewActivity.ContentState(origin: session.origin, paused: session.pause == nil ? nil : t,
                                              action: phase.instruction, target: phase.target, until: until)
        let content = ActivityContent(state: state, staleDate: session.pause == nil ? until : nil)
        if let existing = Activity<BrewActivity>.activities.first(where: {
            $0.attributes.sessionID == session.id && ($0.activityState == .active || $0.activityState == .stale)
        }) {
            Task { await existing.update(content) }
        } else {
            _ = try? Activity.request(attributes: BrewActivity(recipe: r.name, sessionID: session.id),
                                         content: content, pushType: nil)
        }
    }

    private func endLive() {
        guard !store.demonstration else { return }
        let activities = Activity<BrewActivity>.activities
        Task {
            for activity in activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

private struct PhaseDisplay: View {
    let session: Session
    let phase: Phase
    let height: CGFloat
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 68

    var body: some View {
        let compact = height < 460
        let imageHeight = min(188, max(106, height * 0.33))
        VStack(spacing: compact ? 7 : 12) {
            if session.pause != nil {
                Image(systemName: "pause.circle").font(.balance(.largeTitle)).foregroundStyle(Color.clay)
                Text("En pause").editorial(.largeTitle)
                Text("Ne verse pas").font(.balance(.headline))
                Text("Total visé · \(phase.target) g")
            } else if let pour = phase.pour, phase.isPouring {
                Text(phase.stage).captionStyle()
                VStack(spacing: 0) {
                    Text("Total sur la balance").font(.balance(.headline))
                    Text("\(pour.total) g")
                        .font(.custom("ZenKakuGothicNew-Regular", fixedSize: numberSize))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                    Text("\(pour.amount) g à ajouter").font(.balance(.title3))
                }.accessibilityElement(children: .combine)
                PourDrawing(pour: pour, origin: session.origin, paused: nil)
                    .frame(height: imageHeight)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Débit cible").font(.balance(.subheadline))
                    Text(pour.flow).font(.balance(.title)).monospacedDigit()
                }.foregroundStyle(Color.clay).accessibilityElement(children: .combine)
                countdown
            } else {
                Text("Sans verser").captionStyle()
                Text(phase.motion == .swirl ? "Rotation douce" : phase.instruction)
                    .editorial(.largeTitle)
                Illustration(scene: phase.motion == .swirl ? .swirl : (phase.motion == .drain ? .drain : .soak),
                             anchor: session.origin.addingTimeInterval(Double(phase.start)))
                    .frame(height: imageHeight * 1.15)
                if phase.motion == .swirl {
                    Text("Un petit cercle avec le porte-filtre").font(.balance(.headline))
                } else {
                    Text("Total visé · \(phase.target) g").font(.balance(.headline))
                }
                countdown
            }
        }
        .foregroundStyle(Color.pine)
    }

    private var countdown: some View {
        return Group {
            if phase.motion == .swirl {
                Text("Encore \(phase.remaining) s")
            } else if phase.remaining > 0 {
                Text("\(phase.nextLabel) dans \(phase.remaining) s")
            } else {
                Text("Termine dès la dernière goutte")
            }
        }
        .font(.balance(.headline).monospacedDigit())
        .padding(.top, 4)
    }
}

#Preview("Versement guidé") {
    let store: Store = {
        let demo = Store()
        demo.book.sound = false
        demo.book.haptics = false
        demo.session = Session(recipe: Recipe.originals[0], bagID: nil, origin: Date().addingTimeInterval(-3))
        return demo
    }()
    TimerView().environment(store).tint(.pine)
}

#Preview("Gestes du V60") {
    let recipe = Recipe.originals[0]
    let session = Session(recipe: recipe, bagID: nil)
    Grid {
        ForEach([10, 125], id: \.self) { time in
            GridRow {
                PhaseDisplay(session: session, phase: Phase(recipe, time), height: 320)
                if time == 10 {
                    PhaseDisplay(session: session, phase: Phase(recipe, 25), height: 320)
                } else {
                    PhaseDisplay(session: Session(recipe: recipe, bagID: nil, pause: .now),
                                 phase: Phase(recipe, 50), height: 320)
                }
            }
        }
    }
    .multilineTextAlignment(.center)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.parchment)
}
