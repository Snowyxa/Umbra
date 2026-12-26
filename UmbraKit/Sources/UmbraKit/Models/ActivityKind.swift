import Foundation

extension ActivitySummary {
    /// Everything you can do. The first three lines are Umbra's own, in the order they came. The rest is WHOOP's list
    /// (see docs/ACKNOWLEDGEMENTS.md), without its "Other" and its two lab tests. WHOOP's "Soccer" is `football` here.
    /// The raw values are saved on the phone and in backups: never change one.
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case sleep, nap
        case tennis, padel, volleyball, weightlifting, running, walking, biking, cycling, swimming, hiking, football, basketball, yoga, stretching
        case activity
        case americanFootball, australianFootball, badminton, baseball, billiards, bowling, cricket, darts, discGolf, fieldHockey, gaelicFootball
        case golf, hackySack, handball, hurling, kickball, lacrosse, netball, paddleTennis, pickleball, racquetball, rugby, softball, spikeball
        case squash, tableTennis, ultimateFrisbee
        case assaultBike, duathlon, elliptical, handCycling, jumpingRope, mountainBiking, nordicWalking, obstacleCourseRacing, raceWalking, rowing
        case rucking, skiErg, spin, sprintTraining, stadiumSteps, stairmaster, strollerJogging, strollerWalking, trackAndField, trailRunning
        case triathlon, unicycling, verticalClimber, wheelchairPushing
        case barre, barre3, barrys, bodybuilding, f45Training, functionalFitness, gymnastics, hiit, hotYoga, pilates, powerlifting, reformerPilates
        case sculptYoga, solidcore, strengthTrainer, trampoline
        case boxFitness, boxing, fencing, jiuJitsu, judo, kickboxing, martialArts, muayThai, taekwondo, wrestling
        case canoeing, diving, freediving, jetSkiing, kayaking, kiteBoarding, paddleboarding, sailing, surfing, wakeboarding, waterAerobics
        case waterPolo, waterSkiing
        case crossCountrySkiing, curling, iceHockey, iceSkating, skiTouring, skiing, snowShoveling, snowboarding, snowshoeing, winterBiathlon
        case archery, bouldering, horsebackRiding, inlineSkating, motocross, motorRacing, mountaineering, paintball, parkour, polo, rockClimbing
        case rollerHockey, scootering, skateboarding, skydiving, sportFishing
        case ballet, breakdancing, cheerleading, circusArts, dance, musicalPerformance, stagePerformance
        case acupuncture, airCompression, airCompressionNormatec, breathwork, brightLightTherapy, chiropractor, coldShower, contrastTherapy
        case cuddlingWithChild, drySauna, fishing, foamRolling, hotTub, iceBath, increaseAlertness, increaseRelaxation, infraredSauna, knitting
        case massageTherapy, meditation, nonSleepDeepRest, otherRecovery, percussiveMassage, percussiveMassageHypervolt, physicalTherapy
        case playingWithChild, qiGong, redLightTherapy, restorativeYoga, soundHealing, steamRoom, taiChi, vagusNerveStimulation, warmBath
        case airTravel, babywearing, bartending, caddying, chess, cleaning, coaching, commuting, cooking, dedicatedParenting, dj, dogWalking
        case driving, firefighting, gaming, highStressWork, hotDogChallenge, manualLabor, nursingABaby, operationsFlying, operationsMedical
        case operationsTactical, operationsWater, poker, publicSpeaking, pumping, refereeing, thrillRide, toddlerwearing, watchingSports
        case woodchopping, yardWork

        public enum Group: String, Sendable, CaseIterable {
            case rest, ball, cardio, gym, combat, water, winter, outdoor, dance, recovery, everyday, other

            public var title: String {
                switch self {
                case .rest: return "Sleep"
                case .ball: return "Ball and racket"
                case .cardio: return "On foot, wheels and machines"
                case .gym: return "Gym and classes"
                case .combat: return "Fighting"
                case .water: return "Water"
                case .winter: return "Snow and ice"
                case .outdoor: return "Outdoors"
                case .dance: return "Dance and stage"
                case .recovery: return "Recovery"
                case .everyday: return "Work and home"
                case .other: return "Something else"
                }
            }
        }

        public var title: String { facts.title }
        /// The SF Symbol. CI checks on an iPhone that every one exists.
        public var symbol: String { facts.symbol }
        /// How hard it is, in METs (1 = sitting still), after the Compendium of Physical Activities.
        public var met: Double { facts.met }
        public var group: Group { facts.group }

        /// Sleep and naps: rest, counted towards sleep, not strain.
        public var isRest: Bool { self == .sleep || self == .nap }

        /// Training, against sleep, recovery and what you do at work or at home.
        public var isTraining: Bool { ![.rest, .recovery, .everyday].contains(group) }

        /// Lifting: after one of these you can mark what you trained.
        public var isLifting: Bool {
            [.weightlifting, .bodybuilding, .powerlifting, .functionalFitness, .strengthTrainer].contains(self)
        }

        /// A backup from a newer Umbra can hold a kind this one doesn't know. It stays, as a plain activity.
        public init(from decoder: Decoder) throws {
            let text = try decoder.singleValueContainer().decode(String.self)
            self = Kind(rawValue: text) ?? .activity
        }

        private typealias Facts = (title: String, symbol: String, met: Double, group: Group)

        private var facts: Facts {
            switch self {
            case .sleep: return ("Sleep", "moon.fill", 0.95, .rest)
            case .nap: return ("Nap", "powersleep", 0.95, .rest)
            case .tennis: return ("Tennis", "figure.tennis", 7.3, .ball)
            case .padel: return ("Padel", "figure.tennis", 6, .ball)
            case .volleyball: return ("Volleyball", "figure.volleyball", 6, .ball)
            case .weightlifting: return ("Weightlifting", "dumbbell.fill", 5, .gym)
            case .running: return ("Running", "figure.run", 9, .cardio)
            case .walking: return ("Walking", "figure.walk", 3.5, .cardio)
            case .biking: return ("Biking", "bicycle", 4, .cardio)
            case .cycling: return ("Cycling", "figure.outdoor.cycle", 7, .cardio)
            case .swimming: return ("Swimming", "figure.pool.swim", 7, .water)
            case .hiking: return ("Hiking", "figure.hiking", 6, .cardio)
            case .football: return ("Football", "figure.soccer", 7, .ball)
            case .basketball: return ("Basketball", "figure.basketball", 6.5, .ball)
            case .yoga: return ("Yoga", "figure.yoga", 2.5, .gym)
            case .stretching: return ("Stretching", "figure.flexibility", 2.3, .recovery)
            case .activity: return ("Activity", "figure.mixed.cardio", 4, .other)
            case .americanFootball: return ("American football", "figure.american.football", 8, .ball)
            case .australianFootball: return ("Australian football", "figure.australian.football", 8, .ball)
            case .badminton: return ("Badminton", "figure.badminton", 5.5, .ball)
            case .baseball: return ("Baseball", "figure.baseball", 5, .ball)
            case .billiards: return ("Billiards", "circle.grid.3x3.fill", 2.5, .ball)
            case .bowling: return ("Bowling", "figure.bowling", 3.8, .ball)
            case .cricket: return ("Cricket", "figure.cricket", 4.8, .ball)
            case .darts: return ("Darts", "target", 2.5, .ball)
            case .discGolf: return ("Disc golf", "figure.disc.sports", 3, .ball)
            case .fieldHockey: return ("Field hockey", "figure.hockey", 7.8, .ball)
            case .gaelicFootball: return ("Gaelic football", "figure.soccer", 8, .ball)
            case .golf: return ("Golf", "figure.golf", 4.8, .ball)
            case .hackySack: return ("Hacky sack", "figure.soccer", 4, .ball)
            case .handball: return ("Handball", "figure.handball", 8, .ball)
            case .hurling: return ("Hurling/Camogie", "figure.hockey", 8, .ball)
            case .kickball: return ("Kickball", "figure.soccer", 7, .ball)
            case .lacrosse: return ("Lacrosse", "figure.lacrosse", 8, .ball)
            case .netball: return ("Netball", "figure.basketball", 6.5, .ball)
            case .paddleTennis: return ("Paddle tennis", "figure.tennis", 6, .ball)
            case .pickleball: return ("Pickleball", "figure.pickleball", 5, .ball)
            case .racquetball: return ("Racquetball", "figure.racquetball", 7, .ball)
            case .rugby: return ("Rugby", "figure.rugby", 8, .ball)
            case .softball: return ("Softball", "figure.softball", 5, .ball)
            case .spikeball: return ("Spikeball", "figure.volleyball", 6, .ball)
            case .squash: return ("Squash", "figure.squash", 7.3, .ball)
            case .tableTennis: return ("Table tennis", "figure.table.tennis", 4, .ball)
            case .ultimateFrisbee: return ("Ultimate frisbee", "figure.disc.sports", 8, .ball)
            case .assaultBike: return ("Assault bike", "figure.indoor.cycle", 8.5, .cardio)
            case .duathlon: return ("Duathlon", "figure.run", 9, .cardio)
            case .elliptical: return ("Elliptical", "figure.elliptical", 5, .cardio)
            case .handCycling: return ("Hand cycling", "figure.hand.cycling", 6, .cardio)
            case .jumpingRope: return ("Jumping rope", "figure.jumprope", 11, .cardio)
            case .mountainBiking: return ("Mountain biking", "figure.outdoor.cycle", 8.5, .cardio)
            case .nordicWalking: return ("Nordic walking", "figure.hiking", 4.8, .cardio)
            case .obstacleCourseRacing: return ("Obstacle course racing", "figure.run", 9, .cardio)
            case .raceWalking: return ("Race walking", "figure.walk", 6.5, .cardio)
            case .rowing: return ("Rowing", "figure.rower", 7, .cardio)
            case .rucking: return ("Rucking", "figure.hiking", 7, .cardio)
            case .skiErg: return ("Ski erg", "figure.skiing.crosscountry", 7, .cardio)
            case .spin: return ("Spin", "figure.indoor.cycle", 8.5, .cardio)
            case .sprintTraining: return ("Sprint training", "figure.run", 10, .cardio)
            case .stadiumSteps: return ("Stadium steps", "figure.stairs", 8.8, .cardio)
            case .stairmaster: return ("Stairmaster", "figure.stair.stepper", 9, .cardio)
            case .strollerJogging: return ("Stroller jogging", "figure.run", 8, .cardio)
            case .strollerWalking: return ("Stroller walking", "figure.walk", 4, .cardio)
            case .trackAndField: return ("Track & field", "figure.track.and.field", 7, .cardio)
            case .trailRunning: return ("Trail running", "figure.run", 9, .cardio)
            case .triathlon: return ("Triathlon", "figure.run", 8.5, .cardio)
            case .unicycling: return ("Unicycling", "bicycle", 5, .cardio)
            case .verticalClimber: return ("Vertical climber", "figure.climbing", 8, .cardio)
            case .wheelchairPushing: return ("Wheelchair pushing", "figure.roll", 4, .cardio)
            case .barre: return ("Barre", "figure.barre", 3.5, .gym)
            case .barre3: return ("Barre3", "figure.barre", 3.5, .gym)
            case .barrys: return ("Barry's", "figure.highintensity.intervaltraining", 8, .gym)
            case .bodybuilding: return ("Bodybuilding", "dumbbell.fill", 5, .gym)
            case .f45Training: return ("F45 training", "figure.cross.training", 8, .gym)
            case .functionalFitness: return ("Functional fitness", "figure.strengthtraining.functional", 7, .gym)
            case .gymnastics: return ("Gymnastics", "figure.gymnastics", 3.8, .gym)
            case .hiit: return ("HIIT", "figure.highintensity.intervaltraining", 8, .gym)
            case .hotYoga: return ("Hot yoga", "figure.yoga", 4, .gym)
            case .pilates: return ("Pilates", "figure.pilates", 3, .gym)
            case .powerlifting: return ("Powerlifting", "figure.strengthtraining.traditional", 6, .gym)
            case .reformerPilates: return ("Reformer pilates", "figure.pilates", 3, .gym)
            case .sculptYoga: return ("Sculpt yoga", "figure.yoga", 4, .gym)
            case .solidcore: return ("solidcore", "figure.core.training", 5, .gym)
            case .strengthTrainer: return ("Strength trainer", "dumbbell.fill", 5, .gym)
            case .trampoline: return ("Trampoline", "figure.play", 4.5, .gym)
            case .boxFitness: return ("Box fitness", "figure.boxing", 7, .combat)
            case .boxing: return ("Boxing", "figure.boxing", 7.8, .combat)
            case .fencing: return ("Fencing", "figure.fencing", 6, .combat)
            case .jiuJitsu: return ("Jiu jitsu", "figure.martial.arts", 8, .combat)
            case .judo: return ("Judo", "figure.martial.arts", 10, .combat)
            case .kickboxing: return ("Kickboxing", "figure.kickboxing", 9, .combat)
            case .martialArts: return ("Martial arts", "figure.martial.arts", 8, .combat)
            case .muayThai: return ("Muay thai", "figure.kickboxing", 10, .combat)
            case .taekwondo: return ("Taekwondo", "figure.martial.arts", 10, .combat)
            case .wrestling: return ("Wrestling", "figure.wrestling", 6, .combat)
            case .canoeing: return ("Canoeing", "oar.2.crossed", 5, .water)
            case .diving: return ("Diving", "figure.pool.swim", 3, .water)
            case .freediving: return ("Freediving", "figure.open.water.swim", 5, .water)
            case .jetSkiing: return ("Jet skiing", "figure.sailing", 7, .water)
            case .kayaking: return ("Kayaking", "oar.2.crossed", 5, .water)
            case .kiteBoarding: return ("Kite boarding", "figure.surfing", 8, .water)
            case .paddleboarding: return ("Paddleboarding", "figure.surfing", 6, .water)
            case .sailing: return ("Sailing", "figure.sailing", 3, .water)
            case .surfing: return ("Surfing", "figure.surfing", 5, .water)
            case .wakeboarding: return ("Wakeboarding", "figure.surfing", 6, .water)
            case .waterAerobics: return ("Water aerobics", "figure.water.fitness", 5.5, .water)
            case .waterPolo: return ("Water polo", "figure.waterpolo", 10, .water)
            case .waterSkiing: return ("Water skiing", "figure.surfing", 6, .water)
            case .crossCountrySkiing: return ("Cross country skiing", "figure.skiing.crosscountry", 8.5, .winter)
            case .curling: return ("Curling", "figure.curling", 4, .winter)
            case .iceHockey: return ("Ice hockey", "figure.hockey", 8, .winter)
            case .iceSkating: return ("Ice skating", "figure.skating", 7, .winter)
            case .skiTouring: return ("Ski touring", "figure.skiing.crosscountry", 9, .winter)
            case .skiing: return ("Skiing", "figure.skiing.downhill", 6, .winter)
            case .snowShoveling: return ("Snow shoveling", "snowflake", 5.3, .winter)
            case .snowboarding: return ("Snowboarding", "figure.snowboarding", 5.3, .winter)
            case .snowshoeing: return ("Snowshoeing", "figure.hiking", 5.3, .winter)
            case .winterBiathlon: return ("Winter biathlon", "figure.skiing.crosscountry", 8.5, .winter)
            case .archery: return ("Archery", "figure.archery", 4.3, .outdoor)
            case .bouldering: return ("Bouldering", "figure.climbing", 6, .outdoor)
            case .horsebackRiding: return ("Horseback riding", "figure.equestrian.sports", 5.5, .outdoor)
            case .inlineSkating: return ("Inline skating", "figure.skating", 7.5, .outdoor)
            case .motocross: return ("Motocross", "flag.checkered", 4, .outdoor)
            case .motorRacing: return ("Motor racing", "flag.checkered", 3.5, .outdoor)
            case .mountaineering: return ("Mountaineering", "figure.climbing", 8, .outdoor)
            case .paintball: return ("Paintball", "target", 6, .outdoor)
            case .parkour: return ("Parkour", "figure.run", 8, .outdoor)
            case .polo: return ("Polo", "figure.equestrian.sports", 8, .outdoor)
            case .rockClimbing: return ("Rock climbing", "figure.climbing", 7, .outdoor)
            case .rollerHockey: return ("Roller hockey", "figure.hockey", 7.5, .outdoor)
            case .scootering: return ("Scootering", "figure.outdoor.cycle", 5, .outdoor)
            case .skateboarding: return ("Skateboarding", "figure.skating", 5, .outdoor)
            case .skydiving: return ("Skydiving", "wind", 3.5, .outdoor)
            case .sportFishing: return ("Sport fishing", "figure.fishing", 4, .outdoor)
            case .ballet: return ("Ballet", "figure.dance", 5, .dance)
            case .breakdancing: return ("Breakdancing", "figure.dance", 7, .dance)
            case .cheerleading: return ("Cheerleading", "figure.gymnastics", 6, .dance)
            case .circusArts: return ("Circus arts", "figure.gymnastics", 5, .dance)
            case .dance: return ("Dance", "figure.dance", 5.5, .dance)
            case .musicalPerformance: return ("Musical performance", "music.note", 2.5, .dance)
            case .stagePerformance: return ("Stage performance", "theatermasks.fill", 3, .dance)
            case .acupuncture: return ("Acupuncture", "figure.mind.and.body", 1.2, .recovery)
            case .airCompression: return ("Air compression", "figure.cooldown", 1.2, .recovery)
            case .airCompressionNormatec: return ("Air compression (Normatec)", "figure.cooldown", 1.2, .recovery)
            case .breathwork: return ("Breathwork", "wind", 1.2, .recovery)
            case .brightLightTherapy: return ("Bright light therapy", "sun.max.fill", 1.2, .recovery)
            case .chiropractor: return ("Chiropractor", "figure.mind.and.body", 1.2, .recovery)
            case .coldShower: return ("Cold shower", "shower.fill", 1.8, .recovery)
            case .contrastTherapy: return ("Contrast therapy", "thermometer.medium", 1.8, .recovery)
            case .cuddlingWithChild: return ("Cuddling with child", "figure.and.child.holdinghands", 1.5, .recovery)
            case .drySauna: return ("Dry sauna", "flame.fill", 1.5, .recovery)
            case .fishing: return ("Fishing", "figure.fishing", 2, .recovery)
            case .foamRolling: return ("Foam rolling", "figure.rolling", 2.3, .recovery)
            case .hotTub: return ("Hot tub", "bathtub.fill", 1.3, .recovery)
            case .iceBath: return ("Ice bath", "snowflake", 1.5, .recovery)
            case .increaseAlertness: return ("Increase alertness", "wind", 1.2, .recovery)
            case .increaseRelaxation: return ("Increase relaxation", "wind", 1.2, .recovery)
            case .infraredSauna: return ("Infrared sauna", "flame.fill", 1.5, .recovery)
            case .knitting: return ("Knitting", "scissors", 1.3, .recovery)
            case .massageTherapy: return ("Massage therapy", "figure.mind.and.body", 1.2, .recovery)
            case .meditation: return ("Meditation", "figure.mind.and.body", 1, .recovery)
            case .nonSleepDeepRest: return ("Non-sleep deep rest", "figure.mind.and.body", 1, .recovery)
            case .otherRecovery: return ("Other recovery", "figure.cooldown", 1.5, .recovery)
            case .percussiveMassage: return ("Percussive massage", "figure.cooldown", 1.5, .recovery)
            case .percussiveMassageHypervolt: return ("Percussive massage (Hypervolt)", "figure.cooldown", 1.5, .recovery)
            case .physicalTherapy: return ("Physical therapy", "figure.flexibility", 2.5, .recovery)
            case .playingWithChild: return ("Playing with child", "figure.and.child.holdinghands", 3.5, .recovery)
            case .qiGong: return ("Qigong", "figure.taichi", 2.5, .recovery)
            case .redLightTherapy: return ("Red light therapy", "sun.max.fill", 1.2, .recovery)
            case .restorativeYoga: return ("Restorative yoga", "figure.yoga", 2, .recovery)
            case .soundHealing: return ("Sound healing", "music.note", 1, .recovery)
            case .steamRoom: return ("Steam room", "humidity.fill", 1.5, .recovery)
            case .taiChi: return ("Tai chi", "figure.taichi", 3, .recovery)
            case .vagusNerveStimulation: return ("Vagus nerve stimulation", "waveform.path.ecg", 1.2, .recovery)
            case .warmBath: return ("Warm bath", "bathtub.fill", 1.5, .recovery)
            case .airTravel: return ("Air travel", "airplane", 1.3, .everyday)
            case .babywearing: return ("Babywearing", "figure.and.child.holdinghands", 2.5, .everyday)
            case .bartending: return ("Bartending", "wineglass.fill", 2.5, .everyday)
            case .caddying: return ("Caddying", "figure.golf", 4.5, .everyday)
            case .chess: return ("Chess", "brain.head.profile", 1.5, .everyday)
            case .cleaning: return ("Cleaning", "sparkles", 3.3, .everyday)
            case .coaching: return ("Coaching", "megaphone.fill", 4, .everyday)
            case .commuting: return ("Commuting", "tram.fill", 1.5, .everyday)
            case .cooking: return ("Cooking", "fork.knife", 2.5, .everyday)
            case .dedicatedParenting: return ("Dedicated parenting", "figure.and.child.holdinghands", 2.5, .everyday)
            case .dj: return ("DJ", "music.note", 2, .everyday)
            case .dogWalking: return ("Dog walking", "pawprint.fill", 3, .everyday)
            case .driving: return ("Driving", "car.fill", 1.5, .everyday)
            case .firefighting: return ("Firefighting", "flame.fill", 8, .everyday)
            case .gaming: return ("Gaming", "gamecontroller.fill", 1.5, .everyday)
            case .highStressWork: return ("High stress work", "briefcase.fill", 1.8, .everyday)
            case .hotDogChallenge: return ("Hot dog challenge", "fork.knife", 1.5, .everyday)
            case .manualLabor: return ("Manual labor", "hammer.fill", 4.5, .everyday)
            case .nursingABaby: return ("Nursing a baby", "figure.and.child.holdinghands", 1.5, .everyday)
            case .operationsFlying: return ("Operations - flying", "airplane", 2, .everyday)
            case .operationsMedical: return ("Operations - medical", "cross.case.fill", 3, .everyday)
            case .operationsTactical: return ("Operations - tactical", "shield.fill", 5, .everyday)
            case .operationsWater: return ("Operations - water", "water.waves", 5, .everyday)
            case .poker: return ("Poker", "suit.spade.fill", 1.5, .everyday)
            case .publicSpeaking: return ("Public speaking", "megaphone.fill", 1.8, .everyday)
            case .pumping: return ("Pumping", "drop.fill", 1.5, .everyday)
            case .refereeing: return ("Refereeing", "flag.fill", 7, .everyday)
            case .thrillRide: return ("Thrill ride", "ticket.fill", 1.8, .everyday)
            case .toddlerwearing: return ("Toddlerwearing", "figure.and.child.holdinghands", 3, .everyday)
            case .watchingSports: return ("Watching sports", "tv.fill", 1.3, .everyday)
            case .woodchopping: return ("Woodchopping", "hammer.fill", 6, .everyday)
            case .yardWork: return ("Yard work/Gardening", "leaf.fill", 3.8, .everyday)
            }
        }
    }
}

extension ActivitySummary.Kind {
    /// Other words for a kind, Dutch too. Everything else is found by its title.
    private static let words: [(kind: Self, names: Set<String>)] = [
        (.nap, ["nap", "napped", "dutje"]),
        (.sleep, ["slept", "sleep", "sleeping", "bed", "geslapen"]),
        (.padel, ["padel"]),
        (.tennis, ["tennis"]),
        (.volleyball, ["volleyball", "volley", "volleybal"]),
        (.weightlifting, ["weightlifting", "weights", "gym", "lifting", "lifted", "fitness", "strength", "calisthenics", "legs", "leg", "chest", "arms",
                          "shoulders", "squat", "squats", "deadlift", "deadlifts", "bench", "push", "pull"]),
        (.running, ["running", "run", "ran", "jog", "jogging", "gelopen"]),
        (.walking, ["walking", "walk", "walked", "wandeling"]),
        // Getting somewhere by bike, against cycling as a sport.
        (.cycling, ["cycling", "cycled", "cyclist", "wielrennen", "koersen", "spinning"]),
        (.biking, ["bike", "biked", "biking", "bicycle", "fiets", "fietsen", "gefietst"]),
        (.swimming, ["swimming", "swim", "swam", "zwemmen"]),
        (.hiking, ["hiking", "hike", "hiked"]),
        (.football, ["football", "soccer", "voetbal"]),
        (.basketball, ["basketball"]),
        (.yoga, ["yoga"]),
        (.stretching, ["stretching", "stretch", "stretched", "mobility"]),
        (.rowing, ["rowed", "roeien"]),
        (.skiing, ["skied"]),
        (.rockClimbing, ["climbing", "climbed", "klimmen"]),
        (.dance, ["danced", "dancing", "dansen"]),
        (.boxing, ["boxed", "boksen"]),
        (.iceSkating, ["schaatsen"]),
        (.horsebackRiding, ["paardrijden"])
    ]

    /// Finds a kind in plain words ("played table tennis", "gym", "a run").
    public static func find(in text: String) -> Self? {
        func plain(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
        let said = plain(text)
        let titles = allCases.filter { $0 != .activity }.map { (kind: $0, words: plain($0.title)) }
        // Cooking and driving are only meant when that's all you say.
        if let exact = titles.first(where: { $0.words == said }) { return exact.kind }
        // The longest name wins: "table tennis" isn't tennis.
        let named = titles.filter { $0.kind.group != .everyday && $0.words.count <= said.count }
            .sorted { $0.words.count > $1.words.count }
            .filter { title in (0...(said.count - title.words.count)).contains { Array(said[$0..<($0 + title.words.count)]) == title.words } }
        if let long = named.first, long.words.count > 1 { return long.kind }
        let tokens = Set(said)
        if let known = words.first(where: { !$0.names.isDisjoint(with: tokens) }) { return known.kind }
        if let short = named.first { return short.kind }
        let any: Set<String> = ["workout", "activity", "training", "trained", "exercise", "sport"]
        return any.isDisjoint(with: tokens) ? nil : .activity
    }

    /// For the search field of the list: every kind whose name or group has the text in it.
    public static func search(_ text: String) -> [Self] {
        let wanted = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !wanted.isEmpty else { return allCases }
        let byName = allCases.filter { $0.title.lowercased().contains(wanted) }
        let other = words.filter { $0.names.contains { $0.hasPrefix(wanted) } }.map(\.kind)
        return byName + other.filter { !byName.contains($0) }
    }
}
