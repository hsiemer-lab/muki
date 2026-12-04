import Foundation
import MUKICore
import SwiftUI

/// Kurze Anleitungen für die Bibliotheksübungen (Einrichten, 3 Schritte, häufige Fehler).
/// Deutsch und Englisch stehen direkt nebeneinander; die Sprache folgt dem iPhone.
struct ExerciseGuide {
    let setup: String
    let steps: [String]
    let mistakes: [String]
}

enum ExerciseGuides {
    private struct Entry {
        let de: (setup: String, steps: [String], mistakes: [String])
        let en: (setup: String, steps: [String], mistakes: [String])
    }

    static func guide(for seedKey: String?) -> ExerciseGuide? {
        guard let seedKey, let entry = entries[seedKey] else { return nil }
        let german = Locale.current.language.languageCode?.identifier != "en"
        let text = german ? entry.de : entry.en
        return ExerciseGuide(setup: text.setup, steps: text.steps, mistakes: text.mistakes)
    }

    static var breathing: String {
        String(localized: "Atmung: vor der Bewegung einatmen und den Rumpf anspannen, in der anstrengenden Phase ausatmen. Nicht die Luft anhalten, bis dir schwindlig wird.")
    }

    static func symbol(for exercise: Exercise) -> String {
        switch exercise.primaryMuscle {
        case .chest, .shoulders, .triceps: "figure.strengthtraining.traditional"
        case .back, .biceps: "figure.strengthtraining.functional"
        case .abs: "figure.core.training"
        default: exercise.region == .lower ? "figure.cross.training" : "dumbbell.fill"
        }
    }

    // swiftlint:disable line_length
    private static let entries: [String: Entry] = [
        "chest_press_machine": Entry(
            de: ("Sitz so einstellen, dass die Griffe auf Brusthöhe sind. Rücken an die Lehne, Füße fest am Boden.",
                 ["Griffe fassen, Schulterblätter leicht nach hinten-unten ziehen.", "Kontrolliert nach vorn drücken, bis die Arme fast gestreckt sind.", "Langsam zurück, bis du eine Dehnung in der Brust spürst."],
                 ["Schultern ziehen nach vorn und oben.", "Ellbogen ganz durchdrücken oder Gewicht zurückfallen lassen."]),
            en: ("Set the seat so the handles are at chest height. Back against the pad, feet flat.",
                 ["Grip the handles, pull your shoulder blades slightly back and down.", "Press forward under control until your arms are almost straight.", "Return slowly until you feel a stretch in your chest."],
                 ["Shoulders rolling forward and up.", "Locking out hard or letting the weight drop back."])),
        "bench_press": Entry(
            de: ("Auf der Bank liegen, Augen unter der Stange. Griff etwas breiter als schulterbreit, Füße fest am Boden.",
                 ["Schulterblätter zusammen, leichter Bogen im Rücken, Stange aus der Ablage heben.", "Kontrolliert zur unteren Brust senken, Ellbogen etwa 45–70° zum Körper.", "Kraftvoll nach oben drücken, Gesäß bleibt auf der Bank."],
                 ["Stange auf der Brust abfedern lassen.", "Ellbogen zeigen 90° zur Seite – belastet die Schultern."]),
            en: ("Lie on the bench with your eyes under the bar. Grip slightly wider than shoulder width, feet planted.",
                 ["Squeeze your shoulder blades, slight arch, unrack the bar.", "Lower under control to the lower chest, elbows about 45–70° from your body.", "Press up powerfully, keep your glutes on the bench."],
                 ["Bouncing the bar off the chest.", "Flaring elbows to 90° – stresses the shoulders."])),
        "incline_db_press": Entry(
            de: ("Bank auf etwa 30° stellen. Kurzhanteln auf den Oberschenkeln, dann beim Hinlegen auf Schulterhöhe bringen.",
                 ["Hanteln seitlich der oberen Brust, Handflächen zeigen nach vorn.", "Nach oben drücken, oben leicht zueinander führen.", "Langsam bis zur Dehnung absenken."],
                 ["Bank zu steil – dann arbeitet vor allem die Schulter.", "Hanteln unkontrolliert fallen lassen."]),
            en: ("Set the bench to about 30°. Rest the dumbbells on your thighs, bring them to shoulder level as you lie back.",
                 ["Dumbbells beside your upper chest, palms facing forward.", "Press up, bringing them slightly together at the top.", "Lower slowly into a stretch."],
                 ["Bench too steep – then mostly the shoulders work.", "Dropping the dumbbells without control."])),
        "pec_deck": Entry(
            de: ("Sitz so einstellen, dass die Griffe auf Brusthöhe sind. Rücken an die Lehne.",
                 ["Arme leicht gebeugt, Griffe oder Polster fassen.", "In einem Bogen vor der Brust zusammenführen, kurz halten.", "Langsam öffnen, bis die Brust gedehnt ist."],
                 ["Arme strecken oder beugen während der Bewegung.", "Zu weit nach hinten öffnen und Schwung holen."]),
            en: ("Set the seat so the handles are at chest height. Back against the pad.",
                 ["Arms slightly bent, grip the handles or pads.", "Bring them together in an arc in front of your chest, pause briefly.", "Open slowly until your chest is stretched."],
                 ["Straightening or bending the arms during the rep.", "Opening too far and using momentum."])),
        "cable_fly": Entry(
            de: ("Rollen etwa auf Schulterhöhe, Griffe fassen, einen Schritt nach vorn, leichte Schrittstellung.",
                 ["Arme leicht gebeugt, Brust raus.", "Griffe in einem Bogen vor dem Körper zusammenführen.", "Kontrolliert zurück bis zur Dehnung."],
                 ["Mit den Armen drücken statt einen Bogen zu ziehen.", "Oberkörper schwingt mit."]),
            en: ("Pulleys at about shoulder height, grab the handles, step forward into a staggered stance.",
                 ["Arms slightly bent, chest up.", "Bring the handles together in an arc in front of you.", "Return under control into a stretch."],
                 ["Pressing instead of moving in an arc.", "Swinging the torso."])),
        "push_up": Entry(
            de: ("Hände etwas breiter als schulterbreit, Körper von Kopf bis Ferse in einer Linie. Leichter: Knie am Boden oder Hände erhöht.",
                 ["Bauch und Gesäß anspannen.", "Brust bis knapp über den Boden senken, Ellbogen schräg nach hinten.", "Kräftig hochdrücken, Körper bleibt gerade."],
                 ["Hüfte hängt durch oder ragt nach oben.", "Nur halbe Wiederholungen."]),
            en: ("Hands slightly wider than shoulder width, body in a line from head to heels. Easier: knees down or hands elevated.",
                 ["Brace your abs and glutes.", "Lower your chest to just above the floor, elbows angled back.", "Push up powerfully, body stays straight."],
                 ["Sagging or piking hips.", "Only doing half reps."])),
        "lat_pulldown": Entry(
            de: ("Oberschenkelpolster so einstellen, dass du fest sitzt. Griff etwas breiter als schulterbreit.",
                 ["Brust raus, leicht nach hinten lehnen.", "Stange zur oberen Brust ziehen, Ellbogen nach unten führen.", "Kontrolliert nach oben, bis die Arme gestreckt sind."],
                 ["Mit dem Oberkörper Schwung holen.", "Stange in den Nacken ziehen."]),
            en: ("Adjust the thigh pad so you sit firmly. Grip slightly wider than shoulder width.",
                 ["Chest up, lean back slightly.", "Pull the bar to your upper chest, driving the elbows down.", "Return under control until your arms are straight."],
                 ["Using torso momentum.", "Pulling the bar behind the neck."])),
        "seated_row_machine": Entry(
            de: ("Sitz und Brustpolster so einstellen, dass du die Griffe mit gestreckten Armen erreichst.",
                 ["Brust ans Polster, Schultern locker.", "Griffe zum Bauch ziehen, Schulterblätter zusammen.", "Langsam nach vorn, bis die Arme gestreckt sind."],
                 ["Brust vom Polster lösen und reißen.", "Schultern hochziehen."]),
            en: ("Adjust the seat and chest pad so you reach the handles with straight arms.",
                 ["Chest against the pad, shoulders relaxed.", "Pull the handles to your stomach, squeeze your shoulder blades.", "Return slowly until your arms are straight."],
                 ["Leaving the pad and yanking.", "Shrugging the shoulders."])),
        "cable_row": Entry(
            de: ("Füße auf die Stützen, Knie leicht gebeugt, Rücken gerade.",
                 ["Griff mit gestreckten Armen halten, aufrecht sitzen.", "Zum Bauchnabel ziehen, Ellbogen eng am Körper.", "Kontrolliert zurück, Schulterblätter gehen nach vorn."],
                 ["Mit dem Oberkörper weit vor- und zurückschaukeln.", "Runder Rücken."]),
            en: ("Feet on the platform, knees slightly bent, back straight.",
                 ["Hold the handle with straight arms, sit tall.", "Pull to your navel, elbows close to your body.", "Return under control, letting your shoulder blades move forward."],
                 ["Rocking the torso back and forth.", "Rounded back."])),
        "db_row": Entry(
            de: ("Eine Hand und ein Knie auf der Bank, Rücken gerade wie ein Tisch. Hantel hängt unter der Schulter.",
                 ["Rumpf anspannen.", "Hantel zur Hüfte ziehen, Ellbogen nah am Körper.", "Langsam absenken, bis der Arm gestreckt ist."],
                 ["Oberkörper aufdrehen.", "Zur Brust statt zur Hüfte ziehen."]),
            en: ("One hand and knee on the bench, back flat like a table. Dumbbell hangs under your shoulder.",
                 ["Brace your core.", "Row the dumbbell to your hip, elbow close to your body.", "Lower slowly until your arm is straight."],
                 ["Twisting the torso open.", "Pulling to the chest instead of the hip."])),
        "pull_up": Entry(
            de: ("Stange etwas breiter als schulterbreit fassen, frei hängen.",
                 ["Schultern nach unten ziehen, Rumpf anspannen.", "Hochziehen, bis das Kinn über der Stange ist.", "Kontrolliert ganz ablassen."],
                 ["Mit den Beinen Schwung holen.", "Nur halbe Wiederholungen."]),
            en: ("Grip the bar slightly wider than shoulder width, hang freely.",
                 ["Pull your shoulders down, brace your core.", "Pull up until your chin is over the bar.", "Lower all the way under control."],
                 ["Kipping with the legs.", "Only half reps."])),
        "assisted_pull_up": Entry(
            de: ("Gegengewicht wählen: mehr Gewicht = mehr Hilfe. Knie oder Füße auf die Plattform.",
                 ["Griffe fassen, Schultern nach unten.", "Hochziehen, bis das Kinn über den Griffen ist.", "Langsam ablassen."],
                 ["Zu viel Hilfe – die letzten Wiederholungen sollen schwer sein.", "Schwung holen."]),
            en: ("Choose the counterweight: more weight = more help. Knees or feet on the platform.",
                 ["Grip the handles, shoulders down.", "Pull up until your chin is over the handles.", "Lower slowly."],
                 ["Too much assistance – the last reps should be hard.", "Using momentum."])),
        "back_extension": Entry(
            de: ("Polster knapp unter dem Hüftknochen, Fersen unter den Rollen.",
                 ["Arme vor der Brust verschränken.", "Mit geradem Rücken nach unten beugen.", "Hochkommen, bis der Körper eine Linie bildet."],
                 ["Oben ins Hohlkreuz überstrecken.", "Schnell und mit Schwung."]),
            en: ("Pad just below your hip bones, heels under the rollers.",
                 ["Cross your arms over your chest.", "Hinge down with a straight back.", "Come up until your body forms a line."],
                 ["Hyperextending at the top.", "Going fast with momentum."])),
        "deadlift": Entry(
            de: ("Füße hüftbreit, Stange über der Fußmitte. Griff knapp außerhalb der Beine.",
                 ["Hüfte nach hinten, Knie beugen, Rücken gerade, Brust raus.", "Stange nah am Körper hochziehen, Hüfte und Knie gleichzeitig strecken.", "Kontrolliert ablegen, Stange bleibt nah an den Beinen."],
                 ["Runder Rücken.", "Stange weit vor dem Körper."]),
            en: ("Feet hip-width, bar over mid-foot. Grip just outside your legs.",
                 ["Hips back, knees bent, back flat, chest up.", "Pull the bar close to your body, extending hips and knees together.", "Lower under control, keeping the bar close to your legs."],
                 ["Rounded back.", "Bar drifting away from the body."])),
        "shoulder_press_machine": Entry(
            de: ("Sitz so einstellen, dass die Griffe etwa auf Schulterhöhe sind.",
                 ["Rücken an die Lehne, Rumpf anspannen.", "Nach oben drücken, bis die Arme fast gestreckt sind.", "Langsam bis auf Schulterhöhe zurück."],
                 ["Hohlkreuz.", "Ellbogen oben hart durchdrücken."]),
            en: ("Set the seat so the handles are about at shoulder height.",
                 ["Back against the pad, brace your core.", "Press up until your arms are almost straight.", "Return slowly to shoulder height."],
                 ["Arching the lower back.", "Locking the elbows hard at the top."])),
        "db_shoulder_press": Entry(
            de: ("Aufrecht sitzen (Lehne steil) oder stehen, Hanteln auf Schulterhöhe.",
                 ["Rumpf anspannen, Handflächen nach vorn.", "Hanteln über den Kopf drücken.", "Kontrolliert zurück auf Schulterhöhe."],
                 ["Hohlkreuz.", "Hanteln zu weit vor dem Körper."]),
            en: ("Sit upright (steep backrest) or stand, dumbbells at shoulder height.",
                 ["Brace your core, palms facing forward.", "Press the dumbbells overhead.", "Lower under control to shoulder height."],
                 ["Arching the lower back.", "Dumbbells drifting too far forward."])),
        "lateral_raise": Entry(
            de: ("Stehen, Hanteln seitlich, Arme leicht gebeugt.",
                 ["Schultern tief halten.", "Arme seitlich bis etwa Schulterhöhe heben, Ellbogen führen.", "Langsam absenken."],
                 ["Mit dem Körper schwingen.", "Schultern zu den Ohren ziehen."]),
            en: ("Stand with dumbbells at your sides, arms slightly bent.",
                 ["Keep your shoulders down.", "Raise your arms out to about shoulder height, leading with the elbows.", "Lower slowly."],
                 ["Swinging the body.", "Shrugging toward the ears."])),
        "cable_lateral_raise": Entry(
            de: ("Rolle unten, seitlich zum Kabelzug stehen, Griff mit der entfernten Hand.",
                 ["Schulter tief, Arm leicht gebeugt.", "Seitlich bis etwa Schulterhöhe heben.", "Langsam zurück – der Kabelzug hält die Spannung."],
                 ["Oberkörper kippt weg.", "Zu viel Gewicht, Schwung."]),
            en: ("Pulley low, stand side-on, handle in the far hand.",
                 ["Shoulder down, arm slightly bent.", "Raise out to the side to about shoulder height.", "Return slowly – the cable keeps tension."],
                 ["Leaning the torso away.", "Too much weight, momentum."])),
        "reverse_fly": Entry(
            de: ("Gesicht zum Polster, Griffe auf Schulterhöhe.",
                 ["Arme leicht gebeugt, Brust ans Polster.", "Arme in einem Bogen nach hinten führen.", "Langsam zurück nach vorn."],
                 ["Schulterblätter nur zusammenziehen statt Arme zu bewegen.", "Mit Schwung reißen."]),
            en: ("Face the pad, handles at shoulder height.",
                 ["Arms slightly bent, chest against the pad.", "Move your arms back in an arc.", "Return slowly forward."],
                 ["Only squeezing the shoulder blades instead of moving the arms.", "Jerking with momentum."])),
        "face_pull": Entry(
            de: ("Rolle auf Kopfhöhe, Seilgriff, ein Schritt zurück.",
                 ["Seil mit Daumen nach hinten fassen.", "Zum Gesicht ziehen, Hände auseinander, Ellbogen hoch.", "Kurz halten, langsam zurück."],
                 ["Zu viel Gewicht, Oberkörper lehnt sich zurück.", "Ellbogen fallen nach unten."]),
            en: ("Pulley at head height, rope attachment, step back.",
                 ["Grip the rope, thumbs pointing back.", "Pull toward your face, hands apart, elbows high.", "Pause briefly, return slowly."],
                 ["Too much weight, leaning back.", "Elbows dropping."])),
        "biceps_curl_db": Entry(
            de: ("Stehen, Hanteln seitlich, Handflächen nach vorn.",
                 ["Ellbogen am Körper fixieren.", "Hanteln zur Schulter beugen.", "Langsam ganz strecken."],
                 ["Schwung aus dem Rücken.", "Ellbogen wandern nach vorn."]),
            en: ("Stand with dumbbells at your sides, palms forward.",
                 ["Pin your elbows to your sides.", "Curl the dumbbells to your shoulders.", "Lower slowly to full extension."],
                 ["Swinging with the back.", "Elbows drifting forward."])),
        "biceps_curl_machine": Entry(
            de: ("Sitz so einstellen, dass die Ellbogen auf dem Polster am Drehpunkt liegen.",
                 ["Griffe fassen, Oberarme fest aufs Polster.", "Beugen, bis die Hände nah an den Schultern sind.", "Kontrolliert strecken."],
                 ["Ellbogen heben vom Polster ab.", "Nur halbe Bewegung."]),
            en: ("Set the seat so your elbows sit on the pad at the pivot.",
                 ["Grip the handles, upper arms firm on the pad.", "Curl until your hands are near your shoulders.", "Extend under control."],
                 ["Elbows lifting off the pad.", "Only half the range."])),
        "cable_curl": Entry(
            de: ("Rolle unten, Stange oder Seil, aufrecht stehen.",
                 ["Ellbogen am Körper.", "Griff zur Brust beugen.", "Langsam strecken – Spannung bleibt."],
                 ["Mit dem Körper nach hinten lehnen.", "Ellbogen nach vorn."]),
            en: ("Pulley low, bar or rope, stand tall.",
                 ["Elbows at your sides.", "Curl the handle toward your chest.", "Extend slowly – tension stays on."],
                 ["Leaning back.", "Elbows moving forward."])),
        "hammer_curl": Entry(
            de: ("Stehen, Hanteln seitlich, Handflächen zeigen zueinander.",
                 ["Ellbogen am Körper.", "Mit neutralem Griff zur Schulter beugen.", "Langsam strecken."],
                 ["Schwung holen.", "Handgelenke abknicken."]),
            en: ("Stand with dumbbells at your sides, palms facing each other.",
                 ["Elbows at your sides.", "Curl to your shoulders with a neutral grip.", "Lower slowly."],
                 ["Using momentum.", "Bending the wrists."])),
        "triceps_pushdown": Entry(
            de: ("Rolle oben, Stange oder Seil, aufrecht vor dem Kabelzug.",
                 ["Ellbogen am Körper fixieren.", "Nach unten drücken, bis die Arme gestreckt sind.", "Kontrolliert bis etwa 90° zurück."],
                 ["Ellbogen wandern nach vorn.", "Mit dem Oberkörper drücken."]),
            en: ("Pulley high, bar or rope, stand upright facing the cable.",
                 ["Pin your elbows to your sides.", "Push down until your arms are straight.", "Return under control to about 90°."],
                 ["Elbows drifting forward.", "Pushing with the torso."])),
        "overhead_triceps": Entry(
            de: ("Rolle unten oder mittig, Seil, mit dem Rücken zum Kabelzug, Schrittstellung.",
                 ["Ellbogen neben dem Kopf, nach vorn zeigend.", "Arme nach vorn-oben strecken.", "Langsam zurück bis zur Dehnung."],
                 ["Ellbogen gehen weit auseinander.", "Hohlkreuz."]),
            en: ("Pulley low or mid, rope, back to the cable, staggered stance.",
                 ["Elbows beside your head, pointing forward.", "Extend your arms forward and up.", "Return slowly into a stretch."],
                 ["Elbows flaring wide.", "Arching the back."])),
        "dips_machine": Entry(
            de: ("Sitz so einstellen, dass die Griffe seitlich auf Hüfthöhe sind.",
                 ["Aufrecht sitzen, Schultern tief.", "Griffe nach unten drücken, bis die Arme gestreckt sind.", "Langsam nach oben zurück."],
                 ["Schultern ziehen nach oben.", "Zu tief zurück, wenn die Schulter zwickt."]),
            en: ("Set the seat so the handles are at your sides at hip height.",
                 ["Sit tall, shoulders down.", "Push the handles down until your arms are straight.", "Return up slowly."],
                 ["Shoulders shrugging up.", "Going too deep if the shoulder pinches."])),
        "leg_press": Entry(
            de: ("Rücken und Gesäß fest an der Lehne. Füße hüftbreit mittig auf der Platte.",
                 ["Sicherung lösen, Rumpf anspannen.", "Knie in Richtung Brust beugen, Knie zeigen wie die Fußspitzen.", "Durch die ganze Fußsohle zurückdrücken, Knie nicht durchdrücken."],
                 ["Gesäß hebt sich unten von der Lehne ab.", "Knie fallen nach innen."]),
            en: ("Back and glutes firmly against the pad. Feet hip-width in the middle of the platform.",
                 ["Release the safety, brace your core.", "Bend your knees toward your chest, knees tracking over your toes.", "Push back through your whole foot, don't lock your knees."],
                 ["Glutes lifting off the seat at the bottom.", "Knees caving in."])),
        "squat": Entry(
            de: ("Stange auf dem oberen Rücken, nicht im Nacken. Füße etwa schulterbreit, Fußspitzen leicht nach außen.",
                 ["Einatmen, Rumpf fest anspannen.", "Hüfte nach hinten und unten, Knie folgen den Fußspitzen.", "Aus der Hocke kräftig aufstehen, Brust bleibt oben."],
                 ["Knie fallen nach innen.", "Fersen heben ab oder Rücken rundet."]),
            en: ("Bar on your upper back, not the neck. Feet about shoulder-width, toes slightly out.",
                 ["Breathe in, brace hard.", "Sit hips back and down, knees following your toes.", "Drive up out of the squat, chest stays up."],
                 ["Knees caving in.", "Heels lifting or back rounding."])),
        "goblet_squat": Entry(
            de: ("Kurzhantel senkrecht vor der Brust halten, Füße schulterbreit.",
                 ["Ellbogen zeigen nach unten, Rumpf fest.", "Tief zwischen die Knie hocken, Rücken gerade.", "Durch die ganze Fußsohle aufstehen."],
                 ["Fersen heben ab.", "Oberkörper kippt weit nach vorn."]),
            en: ("Hold a dumbbell vertically at your chest, feet shoulder-width.",
                 ["Elbows pointing down, core tight.", "Squat deep between your knees, back straight.", "Stand up through your whole foot."],
                 ["Heels lifting.", "Torso tipping far forward."])),
        "leg_extension": Entry(
            de: ("Rückenlehne so einstellen, dass das Knie am Drehpunkt liegt. Polster vorn am Schienbein über dem Knöchel.",
                 ["Griffe fassen, Gesäß bleibt im Sitz.", "Beine strecken, oben kurz halten.", "Langsam beugen."],
                 ["Mit Schwung hochkicken.", "Gesäß hebt ab."]),
            en: ("Adjust the backrest so your knee is at the pivot. Pad on the front of the shin above the ankle.",
                 ["Hold the handles, keep your glutes in the seat.", "Extend your legs, pause briefly at the top.", "Bend slowly."],
                 ["Kicking up with momentum.", "Glutes lifting."])),
        "leg_curl_seated": Entry(
            de: ("Knie am Drehpunkt, Oberschenkelpolster fest, Unterschenkelpolster über der Ferse.",
                 ["Aufrecht sitzen, Griffe fassen.", "Fersen nach unten-hinten ziehen.", "Langsam zurück, bis die Beine fast gestreckt sind."],
                 ["Zu schnell zurückschnellen lassen.", "Nur halbe Bewegung."]),
            en: ("Knee at the pivot, thigh pad snug, lower pad above the heels.",
                 ["Sit upright, hold the handles.", "Pull your heels down and back.", "Return slowly until your legs are almost straight."],
                 ["Letting it snap back.", "Only half the range."])),
        "leg_curl_lying": Entry(
            de: ("Bauchlage, Knie knapp über der Polsterkante, Rolle über der Ferse.",
                 ["Hüfte bleibt am Polster.", "Fersen Richtung Gesäß ziehen.", "Langsam strecken."],
                 ["Hüfte hebt ab.", "Schwung holen."]),
            en: ("Lie face down, knees just past the pad edge, roller above the heels.",
                 ["Keep your hips on the pad.", "Curl your heels toward your glutes.", "Extend slowly."],
                 ["Hips lifting.", "Using momentum."])),
        "romanian_deadlift": Entry(
            de: ("Stehen, Hanteln vor den Oberschenkeln, Knie leicht gebeugt.",
                 ["Rücken gerade, Rumpf fest.", "Hüfte weit nach hinten schieben, Hanteln nah an den Beinen bis etwa Schienbeinmitte.", "Hüfte nach vorn schieben und aufrichten."],
                 ["Runder Rücken.", "Knie stark beugen – dann wird es eine Kniebeuge."]),
            en: ("Stand with dumbbells in front of your thighs, knees slightly bent.",
                 ["Back flat, core tight.", "Push your hips far back, dumbbells close to your legs to about mid-shin.", "Drive your hips forward to stand."],
                 ["Rounded back.", "Bending the knees a lot – that turns it into a squat."])),
        "hip_thrust": Entry(
            de: ("Oberer Rücken an der Bank, Gewicht (Stange mit Polster) auf der Hüfte, Füße hüftbreit.",
                 ["Kinn leicht zur Brust, Rumpf fest.", "Hüfte hochdrücken, bis Oberkörper und Oberschenkel eine Linie bilden.", "Oben Gesäß anspannen, langsam absenken."],
                 ["Oben ins Hohlkreuz gehen.", "Füße zu nah oder zu weit weg."]),
            en: ("Upper back on the bench, weight (padded bar) on your hips, feet hip-width.",
                 ["Chin slightly tucked, core tight.", "Drive your hips up until torso and thighs form a line.", "Squeeze your glutes at the top, lower slowly."],
                 ["Arching the back at the top.", "Feet too close or too far."])),
        "abductor": Entry(
            de: ("Polster außen an den Knien, Rücken an die Lehne.",
                 ["Griffe fassen.", "Beine kontrolliert nach außen drücken.", "Langsam zurück."],
                 ["Mit Schwung arbeiten.", "Oberkörper nach vorn beugen."]),
            en: ("Pads on the outside of your knees, back against the pad.",
                 ["Hold the handles.", "Push your legs outward under control.", "Return slowly."],
                 ["Using momentum.", "Leaning forward."])),
        "adductor": Entry(
            de: ("Polster innen an den Knien, Startweite so wählen, dass es angenehm dehnt.",
                 ["Rücken an die Lehne.", "Beine kontrolliert zusammendrücken.", "Langsam öffnen."],
                 ["Startweite zu groß.", "Gewicht zurückschnellen lassen."]),
            en: ("Pads on the inside of your knees, start width with a comfortable stretch.",
                 ["Back against the pad.", "Squeeze your legs together under control.", "Open slowly."],
                 ["Start width too wide.", "Letting the weight snap back."])),
        "lunge": Entry(
            de: ("Aufrecht stehen, Hanteln seitlich.",
                 ["Großen Schritt nach vorn.", "Hinteres Knie Richtung Boden senken, vorderes Knie über dem Fuß.", "Über die vordere Ferse zurückdrücken."],
                 ["Vorderes Knie fällt nach innen.", "Schritt zu kurz, Ferse hebt ab."]),
            en: ("Stand tall, dumbbells at your sides.",
                 ["Take a big step forward.", "Lower your back knee toward the floor, front knee over the foot.", "Push back through the front heel."],
                 ["Front knee caving in.", "Step too short, heel lifting."])),
        "calf_raise": Entry(
            de: ("Fußballen auf der Kante, Fersen frei, Polster auf den Schultern.",
                 ["Fersen tief absenken, kurz dehnen.", "So hoch wie möglich auf die Zehen.", "Oben kurz halten, langsam ab."],
                 ["Wippen mit Schwung.", "Nur kleine Bewegung."]),
            en: ("Balls of the feet on the edge, heels free, pads on your shoulders.",
                 ["Lower your heels deep, stretch briefly.", "Rise as high as possible onto your toes.", "Pause at the top, lower slowly."],
                 ["Bouncing.", "Tiny range of motion."])),
        "ab_crunch_machine": Entry(
            de: ("Sitz so einstellen, dass die Griffe oder Polster auf Brust-/Schulterhöhe sind.",
                 ["Rumpf anspannen.", "Oberkörper einrollen, Rippen Richtung Becken.", "Langsam zurück."],
                 ["Mit den Armen ziehen.", "Schwung holen."]),
            en: ("Set the seat so the handles or pads are at chest/shoulder height.",
                 ["Brace your core.", "Curl your torso, ribs toward your pelvis.", "Return slowly."],
                 ["Pulling with the arms.", "Using momentum."])),
        "cable_crunch": Entry(
            de: ("Rolle oben, Seil, vor dem Kabelzug knien, Seil neben dem Kopf.",
                 ["Hüfte bleibt ruhig.", "Oberkörper einrollen, Ellbogen Richtung Knie.", "Langsam aufrollen."],
                 ["Aus der Hüfte nach vorn beugen statt einzurollen.", "Mit den Armen ziehen."]),
            en: ("Pulley high, rope, kneel facing the cable, rope beside your head.",
                 ["Keep your hips still.", "Curl your torso, elbows toward knees.", "Uncurl slowly."],
                 ["Hinging at the hips instead of curling.", "Pulling with the arms."])),
        "hanging_leg_raise": Entry(
            de: ("An der Stange hängen oder im Beinheber auf die Unterarme stützen.",
                 ["Rumpf anspannen, nicht schaukeln.", "Beine (oder Knie) nach oben heben, Becken leicht einrollen.", "Langsam absenken."],
                 ["Schwung aus den Beinen.", "Hohlkreuz."]),
            en: ("Hang from the bar or rest on your forearms in a captain's chair.",
                 ["Brace your core, don't swing.", "Raise your legs (or knees), curling the pelvis slightly.", "Lower slowly."],
                 ["Swinging the legs.", "Arching the back."])),
        "cmj": Entry(
            de: ("Hüftbreit stehen, Arme locker.",
                 ["Kurz in die Hocke, Arme nach hinten.", "Explosiv nach oben springen, Arme schwingen mit.", "Weich und leise landen, Knie über den Füßen."],
                 ["Harte Landung mit gestreckten Knien.", "Knie fallen bei der Landung nach innen."]),
            en: ("Stand hip-width, arms relaxed.",
                 ["Dip quickly into a quarter squat, arms back.", "Jump up explosively, swinging your arms.", "Land softly and quietly, knees over feet."],
                 ["Hard landing with straight knees.", "Knees caving on landing."])),
        "box_jump": Entry(
            de: ("Vor einer stabilen Box stehen. Höhe so wählen, dass du sicher landest.",
                 ["Kurz ausholen.", "Auf die Box springen und weich in einer halben Hocke landen.", "Heruntersteigen, nicht springen."],
                 ["Box zu hoch – Ziel ist Schnellkraft, nicht Höhe.", "Rückwärts herunterspringen."]),
            en: ("Stand in front of a sturdy box. Pick a height you can land safely.",
                 ["Load briefly.", "Jump onto the box and land softly in a half squat.", "Step down, don't jump down."],
                 ["Box too high – the goal is power, not height.", "Jumping down backwards."])),
        "lateral_bound": Entry(
            de: ("Auf einem Bein stehen, leicht gebeugt.",
                 ["Kräftig zur Seite abspringen.", "Auf dem anderen Bein landen und kurz stabilisieren.", "Zur anderen Seite zurückspringen."],
                 ["Knie knickt bei der Landung nach innen.", "Ohne Pause weiterhüpfen, bevor du stabil stehst."]),
            en: ("Stand on one leg, slightly bent.",
                 ["Push off powerfully to the side.", "Land on the other leg and stabilize briefly.", "Bound back to the other side."],
                 ["Knee caving on landing.", "Bouncing on before you're stable."])),
        "nordic_curl": Entry(
            de: ("Knien, Fersen fixiert (Partner oder Gerät), Polster unter den Knien.",
                 ["Körper von Knie bis Kopf gerade.", "So langsam wie möglich nach vorn absenken.", "Mit den Händen abfangen, mit leichtem Abdruck zurück."],
                 ["In der Hüfte abknicken.", "Zu schnell fallen lassen – die Bremsphase zählt."]),
            en: ("Kneel with heels anchored (partner or device), pad under the knees.",
                 ["Body straight from knees to head.", "Lower forward as slowly as possible.", "Catch yourself with your hands, push back lightly."],
                 ["Bending at the hips.", "Dropping fast – the lowering phase is what counts."])),
        "copenhagen": Entry(
            de: ("Seitstütz auf dem Unterarm, oberes Bein liegt mit Knie (leichter) oder Fuß (schwerer) auf einer Bank.",
                 ["Hüfte anheben, Körper in einer Linie.", "Halten oder unteres Bein zur Bank heben.", "Langsam ablegen, Seite wechseln."],
                 ["Hüfte sackt ab.", "Zu schwere Variante zu früh."]),
            en: ("Side plank on your forearm, top leg on a bench at the knee (easier) or foot (harder).",
                 ["Lift your hips, body in a line.", "Hold or raise the bottom leg to the bench.", "Lower slowly, switch sides."],
                 ["Hips sagging.", "Progressing to the hard version too soon."])),
        "single_leg_rdl": Entry(
            de: ("Auf einem Bein stehen, Hantel in der Gegenhand, Standknie leicht gebeugt.",
                 ["Hüfte nach hinten, freies Bein nach hinten strecken.", "Oberkörper senken, bis du die Dehnung hinten am Bein spürst.", "Über die Hüfte aufrichten."],
                 ["Hüfte dreht auf.", "Runder Rücken."]),
            en: ("Stand on one leg, dumbbell in the opposite hand, standing knee slightly bent.",
                 ["Hinge back, extending the free leg behind you.", "Lower your torso until you feel a stretch in the back of the leg.", "Stand up through the hip."],
                 ["Hip rotating open.", "Rounded back."])),
        "bulgarian_split_squat": Entry(
            de: ("Hinterer Fuß auf einer Bank, vorderer Fuß weit genug vorn, Hanteln seitlich.",
                 ["Oberkörper aufrecht oder leicht vorgeneigt.", "Hinteres Knie Richtung Boden senken.", "Über die vordere Ferse hochdrücken."],
                 ["Vorderer Fuß zu nah an der Bank.", "Knie fällt nach innen."]),
            en: ("Rear foot on a bench, front foot far enough forward, dumbbells at your sides.",
                 ["Torso upright or slightly forward.", "Lower your back knee toward the floor.", "Drive up through the front heel."],
                 ["Front foot too close to the bench.", "Knee caving in."])),
        "step_up": Entry(
            de: ("Vor einer Bank oder Box stehen (Knie etwa 90° oben), Hanteln seitlich.",
                 ["Ganzen Fuß auf die Box.", "Über das vordere Bein hochdrücken, hinteres Bein kaum mithelfen lassen.", "Kontrolliert wieder absteigen."],
                 ["Vom hinteren Bein abstoßen.", "Box zu hoch."]),
            en: ("Stand in front of a bench or box (about 90° at the knee on top), dumbbells at your sides.",
                 ["Whole foot on the box.", "Drive up through the front leg, barely helping with the back leg.", "Step down under control."],
                 ["Pushing off the back leg.", "Box too high."])),
        "calf_raise_single": Entry(
            de: ("Auf einem Fuß auf einer Stufe, Fußballen auf der Kante, mit der Hand abstützen.",
                 ["Ferse tief absenken.", "So hoch wie möglich auf die Zehen.", "Langsam ab, Seite wechseln."],
                 ["Wippen.", "Knie beugen und mit dem Bein mithelfen."]),
            en: ("Stand on one foot on a step, ball of the foot on the edge, hand for balance.",
                 ["Lower your heel deep.", "Rise as high as possible onto your toes.", "Lower slowly, switch sides."],
                 ["Bouncing.", "Bending the knee to help."])),
        "pallof_press": Entry(
            de: ("Rolle auf Brusthöhe, seitlich zum Kabelzug stehen, Griff mit beiden Händen vor der Brust.",
                 ["Rumpf fest, Hüfte und Schultern zeigen nach vorn.", "Griff gerade nach vorn drücken und 2 Sekunden halten.", "Zur Brust zurück – nicht verdrehen lassen."],
                 ["Oberkörper dreht zum Kabelzug.", "Zu viel Gewicht."]),
            en: ("Pulley at chest height, stand side-on, handle with both hands at your chest.",
                 ["Core tight, hips and shoulders square.", "Press the handle straight out and hold 2 seconds.", "Return to the chest – resist the rotation."],
                 ["Torso rotating toward the cable.", "Too much weight."])),
        "cable_woodchop": Entry(
            de: ("Rolle oben (oder unten), seitlich stehen, Griff mit beiden Händen.",
                 ["Arme fast gestreckt, Rumpf fest.", "Diagonal über den Körper ziehen, Hüfte und hinterer Fuß drehen mit.", "Kontrolliert zurück."],
                 ["Nur aus den Armen ziehen.", "Unteren Rücken stark verdrehen, Füße fest."]),
            en: ("Pulley high (or low), stand side-on, handle with both hands.",
                 ["Arms almost straight, core tight.", "Pull diagonally across your body, pivoting the hips and back foot.", "Return under control."],
                 ["Pulling only with the arms.", "Twisting the lower back with planted feet."])),
        "med_ball_rot_throw": Entry(
            de: ("Seitlich zu einer Wand, etwa 1–2 m entfernt, Medizinball auf Hüfthöhe.",
                 ["Ausholen: Hüfte und Schultern von der Wand wegdrehen.", "Explosiv aus der Hüfte drehen und den Ball an die Wand werfen.", "Ball fangen, neu ansetzen."],
                 ["Nur aus den Armen werfen.", "Zu schwerer Ball – es geht um Tempo."]),
            en: ("Stand side-on to a wall, about 1–2 m away, ball at hip height.",
                 ["Load: rotate hips and shoulders away from the wall.", "Rotate explosively from the hips and throw the ball at the wall.", "Catch it and reset."],
                 ["Throwing only with the arms.", "Ball too heavy – speed is the point."])),
        "external_rotation": Entry(
            de: ("Rolle auf Ellbogenhöhe, seitlich stehen, Griff mit der entfernten Hand. Handtuch zwischen Ellbogen und Körper.",
                 ["Ellbogen 90° gebeugt, am Körper.", "Unterarm nach außen drehen.", "Langsam zurück."],
                 ["Ellbogen löst sich vom Körper.", "Zu viel Gewicht – leichte Gewichte reichen."]),
            en: ("Pulley at elbow height, stand side-on, handle in the far hand. Towel between elbow and body.",
                 ["Elbow bent 90°, against your side.", "Rotate your forearm outward.", "Return slowly."],
                 ["Elbow leaving your side.", "Too much weight – light loads are enough."])),
    ]
    // swiftlint:enable line_length
}

/// Anleitung als Sheet (Live-Training ⓘ, Übungsdetails).
struct ExerciseGuideView: View {
    let exercise: Exercise
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: ExerciseGuides.symbol(for: exercise))
                            .font(.system(size: 40))
                            .foregroundStyle(Theme.accent.gradient)
                            .frame(width: 56)
                            .accessibilityHidden(true)
                        Text(exercise.name).font(.title3.weight(.semibold))
                    }
                }
                if let guide = ExerciseGuides.guide(for: exercise.seedKey) {
                    Section("Einrichten") { Text(guide.setup) }
                    Section("Ausführung") {
                        ForEach(Array(guide.steps.enumerated()), id: \.offset) { index, step in
                            Label {
                                Text(step)
                            } icon: {
                                Text("\(index + 1)").font(.headline).foregroundStyle(Theme.accent)
                            }
                        }
                        Text(ExerciseGuides.breathing).font(.footnote).foregroundStyle(.secondary)
                    }
                    Section("Häufige Fehler") {
                        ForEach(guide.mistakes, id: \.self) { mistake in
                            Label(mistake, systemImage: "exclamationmark.circle")
                        }
                    }
                } else {
                    Section {
                        Text("Für eigene Übungen gibt es keine fertige Anleitung. Notiere dir Einstellungen und Hinweise in der Übung.")
                            .foregroundStyle(.secondary)
                    }
                }
                if !exercise.note.isEmpty {
                    Section("Deine Notiz") { Text(exercise.note) }
                }
                Section {
                    Text("Allgemeine Hinweise, kein Ersatz für eine Einweisung im Studio. Bei Schmerzen abbrechen.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Anleitung")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Schließen", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly)
                }
            }
        }
    }
}
