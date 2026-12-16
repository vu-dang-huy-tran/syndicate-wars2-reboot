# common.py – gemeinsame Stimmen, Ausrüstungen und Kartenbausteine beider Kampagnen.
from engine import Mission, C, A, O

# Sprecher -> Regieanweisung für die Vertonung (steht in der Sprechtexte-Markdown)
VOICES = {
	"DIRECTOR": "EuroCorp Director – cold, measured corporate baritone, never raises the voice, faint smile in it",
	"ANALYST": "EuroCorp field analyst – calm, precise female operator, light radio filter",
	"HIGH PRIEST": "Leader of the Church of the New Epoch – warm, old, hypnotic; a sermon voice that never hurries",
	"SISTER": "Church field operator – young woman, fervent but controlled, light radio filter",
	"AGENT": "The player's agent – quiet, tired, human; the same voice in both campaigns",
	"DR. ELIAS VOSS": "Neural architect on the run – frightened, sharp, talks fast",
	"ID 4D2E": "Leader of the Unguided in Sector 42 – street voice, defiant, almost laughing",
	"ADRIAN VALE": "EuroCorp communications executive – polished, nervous under the polish",
	"DR. MIRIAM VALE": "Neural ethicist, Adrian's sister – clear, grieving, stubborn",
	"MARCUS RENN": "Orbital engineer – practical, exhausted, dry humour",
	"DANIEL MERCER": "Security officer framed as the mole – angry, disbelieving",
	"MOLE 7E05": "EuroCorp analyst caught leaking – resigned, almost relieved",
	"DR. ANTON WEISS": "Co-author of the Codex, 91 years old – frail voice, steel underneath, no fear left",
	"SUBJECT 117": "The woman whose brain rejects every voice – young, guarded, very quiet",
	"DEACON 6B2F": "Church deacon held by EuroCorp – proud, shaken",
	"BROTHER 5E7A": "The heretic priest – gentle, certain, a little amused",
	"SCIENTIST 3B07": "EuroCorp lab scientist – panicked, whispering",
	"PREACHER 9C1A": "Church street preacher – booming open-air sermon voice",
	"CODEX": "The Codex – genderless synthetic voice, slow, every word weighed; no menace, only patience",
	"WHISPER": "The very last word – all voices of the campaign layered on top of each other, barely audible",
}

# Ausrüstungen (je Agent eine Liste; Gürtelausrüstung wie medikit zählt nicht zum Waffenlimit)
KIT_EXTRACT = [["persuadertron", "uzi", "medikit"], ["minigun", "medikit"], ["long_range_rifle", "uzi"], ["uzi", "medikit"]]
KIT_ASSAULT = [["minigun", "medikit"], ["launcher", "uzi"], ["flamer", "medikit"], ["long_range_rifle", "uzi"]]
KIT_STEALTH = [["molecular_dissolver", "uzi"], ["long_range_rifle", "medikit"], ["repulsor_rifle", "uzi"], ["persuadertron", "uzi"]]
KIT_DEFEND = [["minigun", "medikit"], ["pulse_laser", "medikit"], ["long_range_rifle", "uzi"], ["persuadertron", "uzi", "medikit"]]

ASSET_RELAY = "swo_0859"      # Gittermast mit Schüssel (UTOPIA-Relais, Sendemast)
ASSET_SERVER = "swo_1418"     # Kasten auf Scherenbeinen (Serverblock, Umspannwerk)
ASSET_CONSOLE = "swo_0740"    # kleiner weißer Block (Konsole, Terminal)
ASSET_WALL = "swo_0681"       # schräge Betonmauer (Tor, Schott)
ASSET_TANK = "swo_0024"       # Speichertank (Labor, Synthese)
ASSET_CRATE_A = "swo_0502"    # blaue Frachtkiste
ASSET_CRATE_B = "swo_0503"    # rot gestreifte Kiste
ASSET_TURRET = "swo_0055"     # Geschützturm
ASSET_DOME = "swo_0142"       # gerippte Metallkuppel
ASSET_SHUTTLE = "swo_0499"    # weißer Raumgleiter
ASSET_SILO = "swo_0626"       # drei weiße Silos
ASSET_WRECK = "swo_0421"      # Autowrack


def sh(pos, speaker, text, zoom=55.0, yaw=35.0, pitch=50.0, follow=""):
	"""Eine Einstellung einer Zwischensequenz: Kamera auf pos, Sprecher sagt text (speaker None = nur Bildtext)."""
	return (pos, zoom, yaw, pitch, speaker, text, VOICES.get(speaker, "") if speaker else "", follow)


def wide(m, speaker, text, yaw=20.0):
	"""Totale über die ganze Karte."""
	return sh([0.0, 0.0, 0.0], speaker, text, zoom=max(m.map_size * 0.42, 120.0), yaw=yaw, pitch=62.0)


def radio(m, speaker, text):
	return m.radio(speaker, text, VOICES.get(speaker, ""))


def brief(m, speaker, text):
	m.briefing(speaker, text, VOICES.get(speaker, ""))


def count_rules(m, counter, conds, name, extra=None):
	"""Je Bedingung eine Regel, die den Zähler einmal hochzählt (z. B. je geretteter Person)."""
	for i, cond in enumerate(conds):
		m.rule("%s %d" % (name, i + 1), [cond], [A.counter(counter)] + (extra(i) if extra else []))


def waves(m, waves_list, target_zone, start_cond=None):
	"""Angriffswellen: [(sekunden, [unit ids])] – erscheinen mit Blitz und rennen zur Zielzone."""
	for t, ids in waves_list:
		when = [C.time(t)] if start_cond is None else [start_cond, C.time(t)]
		m.rule("WAVE AT %ds" % t, when, [A.spawn(units=ids, flash=True)] + [A.move(u, target_zone, True) for u in ids])
