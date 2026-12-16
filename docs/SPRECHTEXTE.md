# Sprechtexte – SYNDICATE WARS: THE NEW EPOCH

Alle gesprochenen Zeilen beider Kampagnen. Erzeugt von `tools/campaign/build.py` – Texte bitte dort ändern, nicht hier (sonst überschreibt der nächste Lauf die Änderung).

## So kommen die Audios ins Spiel

1. Je Mission gibt es einen Ordner `missions/audio/<mission>/` (steht unten bei jeder Mission).
2. Jede Zeile hat einen festen **Dateinamen** (`briefing.mp3`, `intro_01.mp3`, `radio_03.mp3`, `outro_01.mp3` …). Die Aufnahme genau so benennen und in den Ordner legen. Andere Endungen (.ogg, .wav) gehen auch – dann im Skript `AUDIO_EXT` anpassen oder mir Bescheid geben.
3. Danach `python tools/campaign/build.py --audio` – das trägt jede vorhandene Datei in die Mission ein, ohne Editor-Änderungen anzufassen. Fehlende Dateien bleiben einfach stumm (Text erscheint trotzdem).

Zeilen ohne Dateinamen (Zeitleiste, Abspann) sind reiner Bildschirmtext und werden nicht vertont.

## Stimmen

- **DIRECTOR** – cold, measured corporate baritone, never raises the voice, faint smile in it
- **ANALYST** – calm, precise female operator, light radio filter
- **HIGH PRIEST** – warm, old, hypnotic; a sermon voice that never hurries
- **SISTER** – young woman, fervent but controlled, light radio filter
- **AGENT** – quiet, tired, human; the same voice in both campaigns
- **DR. ELIAS VOSS** – frightened, sharp, talks fast
- **ID 4D2E** – street voice, defiant, almost laughing
- **ADRIAN VALE** – polished, nervous under the polish
- **DR. MIRIAM VALE** – clear, grieving, stubborn
- **MARCUS RENN** – practical, exhausted, dry humour
- **DANIEL MERCER** – angry, disbelieving
- **MOLE 7E05** – resigned, almost relieved
- **DR. ANTON WEISS** – frail voice, steel underneath, no fear left
- **SUBJECT 117** – young, guarded, very quiet
- **DEACON 6B2F** – proud, shaken
- **BROTHER 5E7A** – gentle, certain, a little amused
- **SCIENTIST 3B07** – panicked, whispering
- **PREACHER 9C1A** – booming open-air sermon voice
- **CODEX** – genderless synthetic voice, slow, every word weighed; no menace, only patience
- **WHISPER** – all voices of the campaign layered on top of each other, barely audible

---

## KAMPAGNE I – EUROCORP

### 01 · WELCOME TO EUROCORP

Ort: NEW YORK · SECTOR 17 · Ordner: `missions/audio/ec01_welcome_to_eurocorp/` · Missionsdatei: `missions/ec01_welcome_to_eurocorp.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Agent. Welcome to EuroCorp. Tonight you stop being a citizen and start being a solution. Sector 17, New York. Doctor Elias Voss, senior neural architect, walked out of our laboratories with classified research and went to ground behind Unguided street muscle. Find him. Recover the research. Bring him back alive – his mind is company property. Your extraction point is marked. EuroCorp is watching. Make us proud.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Drone link is up. Sector 17, twenty-three forty. Light rain, heavy traffic.
- `intro_02.mp3` · **ANALYST**  
  Thermal puts Voss on the ground floor of this house on Ash Lane. Three Unguided guards at the door.
- `intro_03.mp3` · **ANALYST**  
  Your extraction point is the pier on the East River.
- `intro_04.mp3` · **DIRECTOR**  
  Remember: alive. Unless I say otherwise.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Left-click the street to walk, double-click to run. Q and E turn the camera, the mouse wheel zooms.
- `radio_02.mp3` · **ANALYST**  
  Guards! Right-click one to open fire. Hold the button and your whole squad joins in.
- `radio_03.mp3` · **DR. ELIAS VOSS**  
  Stay back! I didn't steal anything. I took back what they made me build. Ask your Director what Harbinger is.
- `radio_04.mp3` · **ANALYST**  
  Agent one carries the Persuadertron. Select him, draw it and right-click Voss.
- `radio_05.mp3` · **DIRECTOR**  
  And if he refuses to come, he does not leave that building. Make it look like an accident. Nobody mourns a heart attack.
- `radio_06.mp3` · **DR. ELIAS VOSS**  
  Fine. I'll walk. But you'll remember this night when they come for you too.
- `radio_07.mp3` · **ANALYST**  
  Voss is down. The coroner will write cardiac arrest.
- `radio_08.mp3` · **ANALYST**  
  The data core is on the desk inside. Left-click it to pick it up.
- `radio_09.mp3` · **ANALYST**  
  Research secured. The core is warm – somebody has been copying it. Get it to the extraction point.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  Good work. The research is home. As for Doctor Voss – history will say whatever we write. Welcome to EuroCorp, Agent.

### 02 · THE UNGUIDED

Ort: NEW YORK · SECTOR 42 · Ordner: `missions/audio/ec02_the_unguided/` · Missionsdatei: `missions/ec02_the_unguided.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  At oh-four-hundred this morning, twenty-three thousand citizens in Sector 42 dropped off UTOPIA. No guidance. No curfew. No fear. We call them the Unguided. They call themselves free. Three relay masts in the district have been cut – stand next to each one and the link will handshake again. Armed rioters hold the streets: secure the district. Their leader is a woman tagged ID 4D2E. Bring her to the transport in one piece. We want to know how they cut the signal.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Sector 42. Three relay masts dark, twenty-three thousand implants silent.
- `intro_02.mp3` · **ANALYST**  
  Their leader moves around the hideout. Unarmed – and wanted alive.
- `intro_03.mp3` · **ANALYST**  
  The prisoner transport waits at the end of Bowery Alley.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Walk an agent up to a relay mast and stand beside it – the link handshakes by itself.
- `radio_02.mp3` · **ANALYST**  
  Relay one is back. Four thousand people just remembered they have jobs. Tip: Ctrl and a number hands that weapon to every selected agent – the minigun is made for crowds.
- `radio_03.mp3` · **ANALYST**  
  Relay two handshaking. The crowds are getting... quieter.
- `radio_04.mp3` · **DIRECTOR**  
  The district is listening again. Now silence the ones still shouting.
- `radio_05.mp3` · **ANALYST**  
  Movement from the east – they are heading for the pump yard to take the mast back.
- `radio_06.mp3` · **ID 4D2E**  
  You can drag me anywhere. The signal is already out. Once you have heard the silence, you never want the noise back.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  Sector 42 is guided again. Interrogate her gently – I want the method, not a martyr.

### 03 · HARBINGER

Ort: LONDON · UTOPIA NETWORK HUB · Ordner: `missions/audio/ec03_harbinger/` · Missionsdatei: `missions/ec03_harbinger.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Interrogation gave us a name: Harbinger. Not a riot – a virus. It rides UTOPIA's own traffic and cuts the guidance link from the inside. Its source is the London Network Hub. The hub's security has been infected; they no longer answer to us. Treat them as hostile – but quietly. A watchman stands at the yard gate. Take him down without a sound and make sure nobody finds him. Then burn the three infected server blocks in the yard. One more thing. The Church of the New Epoch has been preaching about 'awakening' for months. Carry this relic case into the hub and leave it there. When the inspectors arrive, they will find exactly what they expect to find.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  London hub. The yard servers are running hot – that is Harbinger, copying itself.
- `intro_02.mp3` · **ANALYST**  
  One watchman at the west gate. A two-man patrol walks the yard every few minutes.
- `intro_03.mp3` · **ANALYST**  
  Those crates by the south fence throw a deep shadow. Remember it.
- `intro_04.mp3` · **DIRECTOR**  
  The relic case is beside you. Carry it with care. It is the most important weapon you have tonight.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Agent one has the rifle. One clean shot from the shadows – walk, don't run, running draws eyes.
- `radio_02.mp3` · **ANALYST**  
  He's down. The patrol comes round in forty seconds. Left-click the body and drag it into the shadows behind the crates at the south fence. Right-click throws it.
- `radio_03.mp3` · **ANALYST**  
  Patrol is moving. Stay out of their sight.
- `radio_04.mp3` · **ANALYST**  
  Patrol passed. Nobody saw a thing. Now the hub floor.
- `radio_05.mp3` · **DIRECTOR**  
  Perfect. Tomorrow every feed will say the Church set the world on fire.
- `radio_06.mp3` · **ANALYST**  
  Agent three's launcher will do for the servers. Right-click a server block to fire.
- `radio_07.mp3` · **ANALYST**  
  The yard guards heard that. Here they come.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  Harbinger has a face now, and it wears a cassock. That is what the people will believe. And belief, Agent, is a kind of order.

### 04 · THE PERFECT ACCIDENT

Ort: PARIS · RIVE GAUCHE · Ordner: `missions/audio/ec04_the_perfect_accident/` · Missionsdatei: `missions/ec04_the_perfect_accident.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Adrian Vale runs communications for our European board. Tonight he is crossing the Rive Gauche to a press meeting he did not clear with us. Officially, you are his escort. Walk with him to the bridge and keep him alive until he gets there – the Church wants him too. When he reaches the bridge, I will give you the second half of your orders. Paris police patrol this district. They are not ours. Do not give them a reason to look at you.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Rive Gauche, twenty-one fifteen. The sun is going down over the Seine. That bridge is where his walk ends.
- `intro_02.mp3` · **ADRIAN VALE**  
  You're my escort? Good. Walk close and look bored. Tonight I'm going to tell the truth, and the truth deserves an audience.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Church gunmen, north side! Keep Vale breathing – for now.
- `radio_02.mp3` · **DIRECTOR**  
  Vale has been talking to journalists about something called C3. Here is the second half: Adrian Vale dies tonight, on that bridge, in an accident. No police witnesses. No bullets in the news.
- `radio_03.mp3` · **ANALYST**  
  A remote charge is in your kit. Accidents happen to cars all the time.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **ANALYST**  
  Vehicle fire on the bridge. One fatality, identified by implant as Adrian Vale.
- `outro_02.mp3` · **DIRECTOR**  
  A tragedy. Draft the condolences. Use the word 'beloved'.

### 05 · CONTAINMENT

Ort: BERLIN · EUROCORP MEDICAL LABORATORY · Ordner: `missions/audio/ec05_containment/` · Missionsdatei: `missions/ec05_containment.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Harbinger has reached one of our own. The Berlin medical laboratory went dark forty minutes ago. Three scientists on the upper floor are still clean – the ones walking the halls with guns are not. Persuade the survivors to follow you and walk them out; we need at least two. Seal the facility at both pressure-lock consoles outside. Anyone infected does not leave. And recover the research core from the ground floor. Harbinger must not get a copy.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Berlin, oh-three-oh-five. Last train has gone. The laboratory sits on the hill above the Allee.
- `intro_02.mp3` · **ANALYST**  
  One steel wall, two pressure locks. Cameras show three clean heat signatures upstairs. Everything else is moving wrong.
- `intro_03.mp3` · **SCIENTIST 3B07**  
  Is someone there? Please. They were fine yesterday. They just... stopped hearing the voice.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Three ways up the hill: the Waldweg through the woods, the switchback road, the garden lane on the east side. The locks are in the south wall.
- `radio_02.mp3` · **ANALYST**  
  The scientists will not walk past the infected on their own. Your Persuadertron will convince them.
- `radio_03.mp3` · **ANALYST**  
  Two clean scientists on the forecourt. The locks are armed – use the consoles.
- `radio_04.mp3` · **ANALYST**  
  West lock sealed.
- `radio_05.mp3` · **ANALYST**  
  East lock sealed. Nothing gets out now. Including you, if you are slow.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  Containment holds. The research survived. The scientists will be debriefed. Thoroughly.

### 06 · FALSE FLAG

Ort: LAGOS · APAPA FREIGHT YARD · Ordner: `missions/audio/ec06_false_flag/` · Missionsdatei: `missions/ec06_false_flag.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  The Red Hand – the armed wing of the Unguided – takes delivery of a weapons shipment at the Apapa freight yard tonight. Destroy every crate. Then carry this case to the Church mission across the yard and leave it at the door. Inside: a Red Hand armband, a burned prayer book and a list of Church addresses. Frightened churches hire guards. Guards need guns. Guns need EuroCorp. Once the case is there, our friend from the Red Hand will add a little punctuation. Then pull out and let them do the rest.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Apapa, oh-one-thirty. Four crates between the warehouses, Red Hand guards on the crane deck.
- `intro_02.mp3` · **ANALYST**  
  The Church mission is two streets east. The faithful sleep inside.
- `intro_03.mp3` · **ANALYST**  
  Our courier is waiting under the awnings for the signal.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  The yard gate is on Apapa Road. If you would rather not knock, the fence ends at the quay.
- `radio_02.mp3` · **ANALYST**  
  Evidence placed. The courier is on his way. Step back from the mission.
- `radio_03.mp3` · **ANALYST**  
  The mission is burning. Church faithful are pouring out – and they are angry at the right people. Well. At our people. Get to the jetty.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  War is just a market that has stopped pretending. Tomorrow both sides will be our customers.

### 07 · THE PROTECTED

Ort: BERLIN · MITTE APARTMENTS · Ordner: `missions/audio/ec07_the_protected/` · Missionsdatei: `missions/ec07_the_protected.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Doctor Miriam Vale – Adrian Vale's sister – sits on the ethics panel that signs every UTOPIA update. Since the accident she has been asking questions. Questions we would rather answer ourselves. Tonight the Red Hand has put a price on her head. She is to be protected. A grieving sister killed by terrorists would be a second tragedy, and we have used up our allowance. Hold the street outside her apartment for four minutes until the air transport arrives, then take her to it.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Rosenthaler Strasse, twenty-two forty. Three ways into this street. The Red Hand knows all of them.
- `intro_02.mp3` · **DR. MIRIAM VALE**  
  EuroCorp sent bodyguards. How thoughtful. Where were you when my brother's car caught fire?

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Parked cars on Rosenthaler Strasse make decent cover. Keep her behind you – they will come along Oranienburger and from the north.
- `radio_02.mp3` · **ANALYST**  
  She is hit! Get her out of the line of fire!
- `radio_03.mp3` · **ANALYST**  
  Transport on the pad. Persuade her to come along – she will not like it.
- `radio_04.mp3` · **DR. MIRIAM VALE**  
  My brother didn't die in an accident, did he? Don't answer. Your face already did.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  She is safe. Keep her that way. Safe people are easy to find.

### 08 · THE HOSTAGE

Ort: ROME · VIA NOVA · Ordner: `missions/audio/ec08_the_hostage/` · Missionsdatei: `missions/ec08_the_hostage.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Marcus Renn designed the uplink of our lunar station. Twelve hours ago the Church took him from his apartment in Rome. They are holding him on the second floor of the Temple of the New Epoch on the Via Nova. Go in, find Renn, walk him out alive. The Church calls its zealots martyrs. Oblige them – but not near Renn. Once they raise the alarm, expect every zealot in the quarter to come running.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  The temple. Renn's implant pings from the second floor.
- `intro_02.mp3` · **ANALYST**  
  The car waits outside the Porta. Bring him through the gate.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  The temple bells are ringing. Reinforcements moving to cut off your exit.
- `radio_02.mp3` · **MARCUS RENN**  
  EuroCorp? Thank God. They kept asking about the station keys. I told them nothing. I think.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  Renn is home. Have medical check his memory – and what he might have told them.

### 09 · THE NINE

Ort: TOKYO · SHIBA PLAZA · Ordner: `missions/audio/ec09_the_nine/` · Missionsdatei: `missions/ec09_the_nine.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Once a year the Nine – the board that owns EuroCorp – meet in person. This year: Tokyo, the Shiba plaza. Nine people, one plaza, and every enemy we have ever made. You are their shadow. The summit runs five minutes. If more than two of the Nine die, there will be a new board – and the first thing it will do is replace you. Intelligence also reports a militia walker in the district. Militia contracts are not ours this month.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Summit is live. Nine heartbeats on the plaza, all elevated.
- `intro_02.mp3` · **DIRECTOR**  
  Smile for the cameras, Agent. You are part of the furniture today.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Militia spider on the rooftops! Its weak spot is on its back – get above it!
- `radio_02.mp3` · **ANALYST**  
  Strange. The rifle team wears Church colours, but their implants answer to a EuroCorp key.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  The Nine are unharmed. Officially, anyway. The attackers are dead. Officially, they were Church.

### 10 · START A WAR

Ort: NEW YORK · SECTOR 42 · Ordner: `missions/audio/ec10_start_a_war/` · Missionsdatei: `missions/ec10_start_a_war.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  The Church and the Unguided have one thing in common: they both hate us. Tonight we fix that. Preacher 9C1A of the New Epoch holds an open-air sermon on the Sector 42 square. You will be wearing Red Hand faces – the clone fields are already running. Kill the preacher in front of his flock, let them see the Red Hand do it, and walk away. If your disguise slips before he is dead, the whole world sees EuroCorp, and you will wish the Church had found you first.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **PREACHER 9C1A**  
  Brothers, sisters – EuroCorp put a voice in your heads and called it peace. The New Epoch gives you silence and calls it God!
- `intro_02.mp3` · **AGENT**  
  Red Hand faces. Funny. They feel lighter than mine.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Preacher down. The flock saw Red Hand faces. Get out before they see anything else.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **ANALYST**  
  Church temples in six cities are mobilising. Red Hand cells are arming. It has started.
- `outro_02.mp3` · **DIRECTOR**  
  Two enemies busy killing each other are worth more than any weapon we could sell them.

### 11 · THE WRONG MAN

Ort: CHICAGO · NEAR NORTH · Ordner: `missions/audio/ec11_the_wrong_man/` · Missionsdatei: `missions/ec11_the_wrong_man.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Someone inside EuroCorp is feeding the Church. Internal Security cannot find the leak, and the Nine want a name by morning. Daniel Mercer is a name. Mid-level security officer, no family, three complaints on file. Tonight he becomes our mole. Carry the briefcase with the forged transfers into his apartment on the second floor and leave it there. Wipe the building's camera loop at the console outside. The police raid is already scheduled – three minutes after the case is in place. He will deny it. Guilty men always do.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Mercer is home and awake. Second floor, east windows.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Case in place. Raid in three minutes. Do not be here.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DANIEL MERCER**  
  I've served EuroCorp for eleven years! Check the logs – check anything!
- `outro_02.mp3` · **DIRECTOR**  
  We did. The logs say what we told them to say.
- `outro_03.mp3` · **AGENT**  
  He didn't do it.
- `outro_04.mp3` · **DIRECTOR**  
  Nobody asked you, Agent.

### 12 · THE MOLE

Ort: TOKYO · SHINJUKU MARKET · Ordner: `missions/audio/ec12_the_mole/` · Missionsdatei: `missions/ec12_the_mole.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Mercer's arrest did not stop the leak. Data is still flowing to the Church – so the mole is real, and still inside. Analysis traced three couriers in the Shinjuku market who carried packets this week: 3A11, 3A12 and 3A13. Get close enough to each of them for the scanner to read their implant logs. The logs will point to the mole. When they do, the mole will run. Bring him in alive if you can. If you cannot, bring him in.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Three couriers, three logs. Walk close – the scanner needs five metres.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Courier one: packets routed through the medical ethics office.
- `radio_02.mp3` · **ANALYST**  
  Courier two: the ethics office forwards to a EuroCorp analyst workstation.
- `radio_03.mp3` · **ANALYST**  
  Courier three: the workstation belongs to ID 7E05 – and he has just seen us coming. He is running for his files!
- `radio_04.mp3` · **MOLE 7E05**  
  Doctor Vale knew you would come. She said the truth would survive me. Mercer was innocent, you know. You put an innocent man in a cell.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  Miriam Vale. Of course. Grief makes people honest – it is a terrible condition.
- `outro_02.mp3` · **AGENT**  
  Mercer is still in a cell.
- `outro_03.mp3` · **DIRECTOR**  
  And he will stay there. Admitting a mistake is more expensive than making one.

### 13 · BLACKOUT

Ort: SEOUL · HANBIT GRID · Ordner: `missions/audio/ec13_blackout/` · Missionsdatei: `missions/ec13_blackout.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Harbinger is in the power grid of Seoul. It jumps from substation to substation and takes UTOPIA with it. In six minutes it reaches the core. Engineering says one of two substations must die to stop it. Substation North feeds Hanbit General Hospital – four hundred patients on life support. Substation South feeds the UTOPIA relay district – a hundred thousand people would lose their guidance. EuroCorp's position is clear: guidance is life. But you are the one standing there. Destroy one. The grid will forgive you. People may not.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Harbinger's front is moving east to west. Six minutes. Choose quickly.
- `intro_02.mp3` · **ANALYST**  
  Infected militia walkers on both substations.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Substation failing. One more push and there is no going back.
- `radio_02.mp3` · **ANALYST**  
  North is down. The hospital is on batteries. The batteries will not last.
- `radio_03.mp3` · **DIRECTOR**  
  You chose the sick over the guided. Noted. In your file.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **ANALYST**  
  Harbinger stalled at the cut. The core is safe.
- `outro_02.mp3` · **DIRECTOR**  
  Every system needs someone who chooses whom it fails. Tonight that was you. Get used to it.

### 14 · C3

Ort: REYKJAVÍK · COGNITIVE CONTROL CORE · Ordner: `missions/audio/ec14_c3/` · Missionsdatei: `missions/ec14_c3.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  C3 – the Cognitive Control Core – sits outside Reykjavík, under the ice. It is where UTOPIA was born, and the Church has learned its name. Their raiders are already inside. The Nine want the C3 archive erased before anyone reads it. You go in as maintenance technicians. Wipe the two archive terminals at the entrance – the blast door will open. Then take the master core from the basement. The only copy will be ours. If anyone asks what you are doing, you are EuroCorp. That should end the conversation.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Snow, minus nineteen. C3's lights are on but nobody from EuroCorp answers.
- `intro_02.mp3` · **ANALYST**  
  Two terminals, one blast door. The core is below ground.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  C3 lockdown! Automated security is treating you as intruders – it does not know whose you are.
- `radio_02.mp3` · **ANALYST**  
  Blast door open. The lockdown system just woke up as well.
- `radio_03.mp3` · **AGENT**  
  Analyst... these files. Harbinger build logs. Project lead: C3. Signed off by the Nine.
- `radio_04.mp3` · **ANALYST**  
  I didn't see that. Neither did you. Bring the core home.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  The archive is gone. Whatever you think you read, Agent, it was corrupted. That is an order, and a diagnosis.

### 15 · THE LAST WITNESS

Ort: TORONTO · LAKESHORE CARE HOME · Ordner: `missions/audio/ec15_the_last_witness/` · Missionsdatei: `missions/ec15_the_last_witness.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Doctor Anton Weiss is ninety-one years old. He helped write the Codex – the founding protocol that sits on our lunar station and decides who may command UTOPIA. Every other author is dead. The Church found him in a care home in Toronto and they are coming for him tonight. He is the last man alive who can open the Codex. Protect him until the streets are clear, then bring him to the transport. If they get him... no. They will not get him.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **DR. ANTON WEISS**  
  So EuroCorp sends children with guns to save an old man. Do you even know what the Codex is? It is a question. We wrote it so nobody would ever have to answer it.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  His heart is failing. Medics are sending you stimulants – keep yourselves standing, he cannot take much more.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DR. ANTON WEISS**  
  You saved my life. That does not mean I will open your door.
- `outro_02.mp3` · **DIRECTOR**  
  He will. Everyone does, eventually.

### 16 · THE CURE

Ort: MUMBAI · DHARAVI CLINIC · Ordner: `missions/audio/ec16_the_cure/` · Missionsdatei: `missions/ec16_the_cure.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  We are no longer the only ones studying Harbinger. The Church has synthesised a cure in a clinic in Dharavi – reconnecting the Awakened, they claim, to 'God's frequency'. If they can reconnect people, they can own them. Steal the sample case from the clinic's first floor. Destroy the three synthesis tanks in the yard behind it. A cure belongs to whoever sells it.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Three synthesis tanks. Pressurised. Do not stand next to them when they go.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Sample analysis... this is not a cure. It is a patch. It writes a new voice over the old silence.
- `radio_02.mp3` · **AGENT**  
  Like UTOPIA does.
- `radio_03.mp3` · **ANALYST**  
  I will log that as interference.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  Good. Now only one voice gets to fill the silence. Ours.

### 17 · SUBJECT 117

Ort: HONG KONG · TEMPLE STREET NIGHT MARKET · Ordner: `missions/audio/ec17_subject_117/` · Missionsdatei: `missions/ec17_subject_117.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  The cure has a source. Both cures do. Every sample traces back to one person: Subject 117 of the C3 trials, the only human brain that ever rejected both UTOPIA and Harbinger. She escaped the programme years ago and lives under an ID nobody bothered to check: zero-one-one-seven. She is somewhere in the Temple Street night market. So is the Church. Find her, persuade her, and keep her breathing until extraction. She is not a person any more, Agent. She is a key.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Two thousand implants in that market. One of them is silent. Find the silence.
- `intro_02.mp3` · **SUBJECT 117**  
  Everyone wants what's in my head. Nobody ever asked me what I want.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Church hunters converging on the market. They want her as much as we do.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **SUBJECT 117**  
  You could let me go. Right here. Nobody would know.
- `outro_02.mp3` · **AGENT**  
  ...I would know.
- `outro_03.mp3` · **DIRECTOR**  
  Load her up.

### 18 · THE PRISONER EXCHANGE

Ort: CAIRO · QASR AL-NIL PLAZA · Ordner: `missions/audio/ec18_the_prisoner_exchange/` · Missionsdatei: `missions/ec18_the_prisoner_exchange.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  The Church has Doctor Weiss. Yes – while you were busy with Subject 117, they took him from our clinic. They offer an exchange: Weiss for Deacon 6B2F, the High Priest's own nephew, whom we have been keeping. Walk the deacon to the exchange point on the plaza – he will follow you if you ask nicely. When the deacon is on the plaza, they release Weiss. Persuade Weiss to come with you and walk him out. Expect the Church to cheat. We certainly would.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Plaza is quiet. Too quiet. Their snipers are up – ours too.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **DEACON 6B2F**  
  Tell your Director that God keeps better records than EuroCorp.
- `radio_02.mp3` · **ANALYST**  
  Shots fired! Not ours! The first shot came from a bystander – UTOPIA-guided. His implant received a command from an automated threat model. Nobody signed it.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DR. ANTON WEISS**  
  Your machine fired that shot, young man. Nobody pulled the trigger. That is what we built. That is what the Codex was meant to stop.

### 19 · THE CODEX

Ort: MOSCOW · CATHEDRAL OF THE NEW EPOCH · Ordner: `missions/audio/ec19_the_codex/` · Missionsdatei: `missions/ec19_the_codex.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Weiss has given us the last thing we needed: the Codex key is not code. It is a physical seal, kept by the Church in the vault beneath their Moscow cathedral since the founding. Take it. The cathedral runs its own radar – destroy it, and the Church cannot call for help. With Renn's codes, Weiss's knowledge and Subject 117's mind, the seal opens the Codex – and the Codex opens humanity. This is the last time you will need to break into a church. After tonight, they will be ours too.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Cathedral radar is live on the roof. The vault is one floor below the nave.
- `intro_02.mp3` · **HIGH PRIEST**  
  EuroCorp. You come into a house of God for a key you do not understand. The Codex is not a throne. It is a judgement – and it will judge you.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **ANALYST**  
  Seal secured. It is warm. It should not be warm.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DIRECTOR**  
  The shuttle is fuelled. Next stop: the Moon.

### 20 · ORBITAL

Ort: THE MOON · LUNAR STATION TYCHO · Ordner: `missions/audio/ec20_orbital/` · Missionsdatei: `missions/ec20_orbital.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **DIRECTOR**  
  Lunar Station Tycho. The Codex has run there in silence for ninety-five years. The Church launched an hour ahead of us – their zealots are already in the domes, and the station's own walkers have been woken up. Destroy the three defence turrets, sweep the station, and bring all four of you into the Codex chamber. Renn's codes are loaded. Weiss is on the shuttle. Subject 117 is sedated. When the chamber opens, EuroCorp writes the last line of human history. Agent – this is what you were made for.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **ANALYST**  
  Touchdown. No atmosphere, no civilians, no excuses.
- `intro_02.mp3` · **DIRECTOR**  
  There it is. Ninety-five years of silence behind one door.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **CODEX**  
  Authorisation received. Corporate key. Neural key. Founder key.
- `outro_02.mp3` · **DIRECTOR**  
  Do it. Write the command.
- `outro_03.mp3` · **CODEX**  
  Command is not the question.
- *(Bildschirmtext)* THE EUROCORP RECORD ENDS HERE. THE CHURCH REMEMBERS IT DIFFERENTLY.

---

## KAMPAGNE II – CHURCH OF THE NEW EPOCH

### 01 · THE AWAKENED

Ort: NEW YORK · SECTOR 42 · Ordner: `missions/audio/ch01_the_awakened/` · Missionsdatei: `missions/ch01_the_awakened.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Children. Sector 42 has awoken. Twenty-three thousand souls have heard silence for the first time in their lives – and EuroCorp is sending riot squads to put the voices back. They are herding the Awakened into holding pens on the market square. Break the pens and free the people; they will run to our sanctuary on their own. Guard their way. Do not harm the Awakened, even the ones who throw stones at you. They do not yet know who their friends are.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Sector 42 at dawn. The pens are on the square, the police headquarters behind them.
- `intro_02.mp3` · **SISTER**  
  Six of them in the pen. They are singing. EuroCorp hates the singing.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  Left-click the street to walk, double-click to run. Q and E turn the view, the wheel brings it closer.
- `radio_02.mp3` · **SISTER**  
  Three officers guard the pen. Right-click one to open fire – hold it, and all four of you strike together.
- `radio_03.mp3` · **SISTER**  
  More police from their headquarters! Stand between them and the Awakened.
- `radio_04.mp3` · **SISTER**  
  The pens are open! The Awakened are running for the sanctuary – cover them!

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Today they were freed from EuroCorp. Tomorrow we teach them what to do with their freedom.

### 02 · THE DEFECTOR

Ort: NEW YORK · SECTOR 17 · Ordner: `missions/audio/ch02_the_defector/` · Missionsdatei: `missions/ch02_the_defector.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  A man named Elias Voss has reached out to us. He built EuroCorp's mind-cages, and now he wishes to confess. EuroCorp has named him a thief and sent its agents to collect him. Reach him first. Bring him, and the proof he carries, to our safehouse. EuroCorp will arrive within minutes of you. Be faster than their certainty.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Voss signalled from the ground floor. He is alone. For now.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  Agent one carries the Persuadertron. Select him, draw it and right-click Voss.
- `radio_02.mp3` · **SISTER**  
  EuroCorp agents on the street! Three of them, heavy weapons.
- `radio_03.mp3` · **DR. ELIAS VOSS**  
  You're the Church? Fine. Anyone but them. Everything is on that core – C3, Harbinger, all of it.
- `radio_04.mp3` · **SISTER**  
  The core lies on his desk. Left-click it to take it.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **DR. ELIAS VOSS**  
  They'll say I stole it. I'll say I built it. Both of us will be telling the truth.

### 03 · HARBINGER

Ort: LONDON · UTOPIA NETWORK HUB · Ordner: `missions/audio/ch03_harbinger/` · Missionsdatei: `missions/ch03_harbinger.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  EuroCorp has told the world that the Church created Harbinger. Their inspectors found our relic in the burned hub. We know who put it there. In a few minutes an evidence officer will carry it to a police van – once it is in their vault, the lie becomes a fact. Stop him. Take back the relic, copy the hub's own logs from the first floor – they will show who truly wrote the virus – and bring both to our van. Two EuroCorp agents guard the logs. The police are not our enemy tonight. Only the lie is.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  The officer has the relic in sight. Once he reaches that van, it is gone.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  The logs are signed with a EuroCorp key. C3. Does that mean anything to anyone?

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Harbinger was born in their house. Let the world hear it – but not yet. Truth is a weapon. One fires it only once.

### 04 · THE MAN WHO KNEW TOO MUCH

Ort: PARIS · RIVE GAUCHE · Ordner: `missions/audio/ch04_the_man_who_knew_too_much/` · Missionsdatei: `missions/ch04_the_man_who_knew_too_much.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Adrian Vale speaks for EuroCorp's board. Tonight he wants to speak for himself: he will tell the press what C3 is. EuroCorp has given him an escort, and the escort has orders to kill him on the river bridge. Shadow him through the Rive Gauche. When the escort turns, protect him. Then bring him to our car. He will not trust you. He has no reason to trust anyone tonight.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Vale is walking. Keep your distance until the bridge.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  His own escort is drawing weapons! Protect him!
- `radio_02.mp3` · **ADRIAN VALE**  
  The Church? God help me. Fine – drive.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **SISTER**  
  We have him. ...Priest, EuroCorp has just announced Vale's death. Car fire on the bridge. They identified the body by implant.
- `outro_02.mp3` · **ADRIAN VALE**  
  Then whose body is it?
- `outro_03.mp3` · **HIGH PRIEST**  
  Someone whose ID they rewrote. Welcome to the afterlife, Mr. Vale. It is quieter here.

### 05 · THE EXTRACTION

Ort: BERLIN · EUROCORP CLINIC · Ordner: `missions/audio/ch05_the_extraction/` · Missionsdatei: `missions/ch05_the_extraction.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Adrian Vale lives, and he asks one thing of us: his sister. Doctor Miriam Vale is held 'for her protection' on the second floor of a EuroCorp clinic in Berlin. Protection is the word they use for cages. You will walk in wearing the face of the night doctor, D0C7. As long as no one sees through it, the guards will hold the doors for you. Find her, convince her, bring her out.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Clone field holding. You are Doctor D0C7 now. Walk like you are bored.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  They have seen through the face! Move!
- `radio_02.mp3` · **DR. MIRIAM VALE**  
  Adrian is alive? ...Then everything they told me was a lie. Good. Lies I can work with.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Brother and sister, alive and together. EuroCorp will call it a kidnapping. Let them. Every story they tell about us makes ours sound truer.

### 06 · THE FALSE FLAG

Ort: LAGOS · APAPA FREIGHT YARD · Ordner: `missions/audio/ch06_the_false_flag/` · Missionsdatei: `missions/ch06_the_false_flag.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  The Red Hand burned our mission in Lagos last night. Their armband was found in the ashes, beside a list of our addresses. Tonight a convoy brings them fresh weapons through the Apapa freight yard. Destroy the convoy. Let the Red Hand learn that the New Epoch does not turn the other cheek.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  The mission still smells of smoke. The yard is two streets west.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **SISTER**  
  Priest... the crates. They are stamped EuroCorp. Factory sealed. The Red Hand was being armed by EuroCorp – and the armband in our ashes...
- `outro_02.mp3` · **HIGH PRIEST**  
  ...was left for us to find. Say nothing to the faithful. Anger is useful, even when it is aimed at the wrong target.

### 07 · THE PROTECTED

Ort: TOKYO · SHINJUKU SAFE HOUSE · Ordner: `missions/audio/ch07_the_protected/` · Missionsdatei: `missions/ch07_the_protected.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  EuroCorp knows Miriam Vale is with us. Tonight their cleaners come to the safe house in Shinjuku. She must live: Miriam has begun to write down everything her brother knew, and every word is a nail in EuroCorp's coffin. Hold the street for four minutes until our transport arrives. Our medic is on the roof – when you bleed, the faithful will patch you.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **DR. MIRIAM VALE**  
  I'm not writing for your Church, you know. I'm writing for everyone. When this is done, I'll publish against you too.
- `intro_02.mp3` · **HIGH PRIEST**  
  Of course you will, child. Truth has no allies. That is why it needs protectors.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  Medic's stimulants are on you. Stand up and fight.
- `radio_02.mp3` · **SISTER**  
  Miriam is hit! Pull her back from the windows!

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  She lives, and she writes. Let us hope she writes kindly of us.

### 08 · THE HOSTAGE

Ort: ROME · EUR TOWERS · Ordner: `missions/audio/ch08_the_hostage/` · Missionsdatei: `missions/ch08_the_hostage.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Marcus Renn holds the codes to EuroCorp's lunar station – the station that guards the Codex. We do not wish to hurt him. We wish him to stop helping them. He lives on the third floor of a guarded tower in the EUR district. Bring him to our temple. Gently, if he allows it.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Third floor. EuroCorp guards on the ground floor and at his door.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **MARCUS RENN**  
  You're the Church? I'm an engineer, not a sinner. What do you want with a man who builds antennas?
- `radio_02.mp3` · **SISTER**  
  Only what you know.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Treat him well. A guest remembers kindness. A prisoner remembers everything else.

### 09 · THE NINE

Ort: TOKYO · SHIBA PLAZA · Ordner: `missions/audio/ch09_the_nine/` · Missionsdatei: `missions/ch09_the_nine.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  The Nine meet in Tokyo, and the whole world watches the summit feed. Walk in wearing ordinary faces. Reach the broadcast mast on the plaza and give the world the C3 logs. Then leave. We are not assassins, children. A martyred board would only make EuroCorp holy.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Clone fields up. You are nobody now. Nobody is welcome everywhere.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  Gunmen in the crowd! Red Hand colours – they are going for the Nine!
- `radio_02.mp3` · **HIGH PRIEST**  
  Protect them. If the Nine die tonight, the world will say we did it.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **SISTER**  
  The feed cut out before the upload finished. EuroCorp is showing footage of us shooting on the plaza.
- `outro_02.mp3` · **HIGH PRIEST**  
  Then they will show the half that suits them. As will we.

### 10 · THE WAR

Ort: NEW YORK · SECTOR 42 · Ordner: `missions/audio/ch10_the_war/` · Missionsdatei: `missions/ch10_the_war.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Preacher 9C1A was murdered in front of his flock by Red Hand gunmen. The faithful demand blood. I demand it too. The Red Hand armory sits in the south-east of Sector 42. Destroy it, and every Red Hand fighter who defends it. And watch the temple – they will try to bomb our steps while you are away.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  A Red Hand runner is heading for our steps with a charge. Stop him, or pull the bomb off the wall.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  The charge is on the steps! Thirty seconds – pick it up or shoot it loose!
- `radio_02.mp3` · **SISTER**  
  Priest, we scanned the killers from the sermon. Their faces were Red Hand. Their implants were clones. EuroCorp clone fields.
- `radio_03.mp3` · **HIGH PRIEST**  
  Keep fighting. The faithful are already marching. A war does not stop because it was started by a lie.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  We have won a battle in a war someone else declared. Remember the feeling. It is the feeling of being used.

### 11 · THE WRONG MAN

Ort: CHICAGO · LOWER WACKER · Ordner: `missions/audio/ch11_the_wrong_man/` · Missionsdatei: `missions/ch11_the_wrong_man.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  EuroCorp has found its mole: Daniel Mercer, a security officer who has never spoken to us in his life. They know he is innocent. Tonight they move him to a prison that appears on no map, by armoured van, under an air patrol. Stop the van. Free him. An innocent man owes us nothing – which makes him the most valuable witness of all.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  The van stopped for a checkpoint. Six officers inside, one air patrol overhead.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **DANIEL MERCER**  
  You're the Church? I spent eleven years hunting you. And you're the ones who came.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Remember this, Daniel. They called you guilty to save themselves. We call you free to save you. Choose which story you want to live in.

### 12 · THE HERETIC

Ort: ROME · TEMPLE OF THE NEW EPOCH · Ordner: `missions/audio/ch12_the_heretic/` · Missionsdatei: `missions/ch12_the_heretic.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  There is a priest in our own temple, Brother 5E7A, who preaches that the Codex should be destroyed, not opened. The Synod has declared him a heretic, and some of our zealots have taken that as permission to kill him. I have not given that permission. Protect him from our own people and bring him to me. A heretic who lives may still be useful. A heretic who dies becomes a saint.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **BROTHER 5E7A**  
  You protect me on the orders of the man who wants me silenced. Ask yourselves why a Church needs a machine to speak to God.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  Zealots blocking the piazza! They will not let him pass!
- `radio_02.mp3` · **SISTER**  
  The brother is bleeding! Get between him and them!

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Brother. You say we should destroy the Codex. I say we should hear it. Let us see whose faith survives the Moon.

### 13 · THE BLACKOUT

Ort: SEOUL · HANBIT DISTRICT · Ordner: `missions/audio/ch13_the_blackout/` · Missionsdatei: `missions/ch13_the_blackout.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Seoul is going dark. EuroCorp is cutting the power to stop Harbinger, and the Hanbit hospital is first. Our people are already there with lanterns. When the lights die, walk the patients and the Awakened through the dark streets to our shelter. Looters are out, and EuroCorp security does not care who it shoots in the dark. In the dark, people remember who came for them.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  A EuroCorp technician is walking to the hospital's power box. He is just following a schedule.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  The lights are out. They are walking – stay with them!

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  EuroCorp says the grid chose. The grid says it obeyed a schedule. Someone, somewhere, wrote that schedule and went home to sleep.

### 14 · THE C3 ARCHIVE

Ort: REYKJAVÍK · COGNITIVE CONTROL CORE · Ordner: `missions/audio/ch14_the_c3_archive/` · Missionsdatei: `missions/ch14_the_c3_archive.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  EuroCorp means to erase C3 forever. Its archive holds the birth certificate of Harbinger – and of UTOPIA itself. Their agents are wiping it as we speak; in five minutes nothing will be left. Open the blast door at the entrance console, take the core from the basement, and bring it to our plane.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  The wipe is running. Every second, another year of their history disappears.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  Priest... the archive holds a second file. Our founding charter. The prophecies of the New Epoch – they were drafted here, at C3. The Church was a EuroCorp project.
- `radio_02.mp3` · **HIGH PRIEST**  
  Bring the core home. Unopened.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Every faith begins with a story somebody wrote. That does not make the faith a lie. It makes it ours.

### 15 · WEISS

Ort: TORONTO · LAKESHORE CARE HOME · Ordner: `missions/audio/ch15_weiss/` · Missionsdatei: `missions/ch15_weiss.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Doctor Anton Weiss wrote the Codex. EuroCorp guards him as a vault guards gold. Tonight the guard changes, and for a few minutes the care home is nearly empty. Bring the old man out. He will not thank you. His heart is weak – keep him out of the crossfire.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Shift change in ninety seconds. Go.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **DR. ANTON WEISS**  
  The Church now. Of course. Ninety-one years, and the only thing that changes is the colour of the hands that carry me.
- `radio_02.mp3` · **SISTER**  
  His heart is fluttering. No running – walk him, and shield him.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Doctor. We only want you to open the Codex, so that God may speak through it.
- `outro_02.mp3` · **DR. ANTON WEISS**  
  God does not need a transmitter, Priest. You do.

### 16 · THE CURE

Ort: MUMBAI · EUROCORP BIOWORKS · Ordner: `missions/audio/ch16_the_cure/` · Missionsdatei: `missions/ch16_the_cure.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  EuroCorp has stolen our cure – the treatment that returns the Awakened to God's frequency. They will use it to put their own voice back into every head. Their bioworks in Mumbai synthesise it in bulk. Destroy every vat in the yard and take back our formula from the laboratory.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Four vats. When one goes, the others feel it.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  A vat is cracking – stand clear!
- `radio_02.mp3` · **SISTER**  
  The formula... ours and theirs are the same molecule, Priest. Only the label is different.
- `radio_03.mp3` · **HIGH PRIEST**  
  Then all that matters is whose voice it carries.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  The vats are ash. The voice will be ours.

### 17 · SUBJECT 117

Ort: HONG KONG · NATHAN ROAD · Ordner: `missions/audio/ch17_subject_117/` · Missionsdatei: `missions/ch17_subject_117.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  Both cures come from one woman – the only mind that ever refused every voice. Subject 117. EuroCorp is moving her across Hong Kong tonight under guard. Free her. She is not a weapon, whatever EuroCorp thinks. She is a sign.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Transport stopped on Nathan Road. Four guards and a patrol car.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SUBJECT 117**  
  A sign? Last week I was a key. Before that, a patient. Before that, a number. You all keep giving me names, and none of them are mine.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **AGENT**  
  Then tell us what to call you.
- `outro_02.mp3` · **SUBJECT 117**  
  Nobody's ever asked.

### 18 · THE PRISONER EXCHANGE

Ort: CAIRO · QASR AL-NIL PLAZA · Ordner: `missions/audio/ch18_the_prisoner_exchange/` · Missionsdatei: `missions/ch18_the_prisoner_exchange.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  EuroCorp offers to return our Deacon 6B2F – my sister's son – in exchange for Doctor Weiss. I have agreed. I have also placed our faithful on every rooftop of the plaza. EuroCorp will have done the same. Walk Weiss to the exchange point. Bring our deacon home. If shots are fired, make sure they are not ours.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **DR. ANTON WEISS**  
  An old man traded like a coin. At least you are honest about it. EuroCorp would have called it a transfer.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **SISTER**  
  Shots! Not ours – a bystander, UTOPIA-guided. His implant took a command from a EuroCorp threat model. Nobody signed it.
- `radio_02.mp3` · **HIGH PRIEST**  
  And our rooftops answered on their own. The prophecy engine marked this plaza as a martyrdom site an hour ago. I never read the warning.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Two machines started a battle on a plaza, and two old men let them. Remember that, when you pray.

### 19 · THE CODEX

Ort: BAIKONUR · LAUNCH COMPLEX 7 · Ordner: `missions/audio/ch19_the_codex/` · Missionsdatei: `missions/ch19_the_codex.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  EuroCorp has taken the seal from our cathedral. It does not matter. The seal opens the Codex – but the only shuttle that can still reach the Moon tonight stands at Baikonur, fuelled for EuroCorp, guarded by hired militia. Cut the barracks' supply, silence the guns, take the launch codes from the control tower, and board. We go to the Moon before them – or with them, in pieces.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Launch complex seven. Militia walker on patrol, air patrol above.
- `intro_02.mp3` · **HIGH PRIEST**  
  Look at it. Ninety-five years ago they hid the Codex on the Moon so that no one on Earth could reach it.

**ZWISCHENSEQUENZ ZUM SIEG**

- `outro_01.mp3` · **HIGH PRIEST**  
  Tonight, children, we are no longer on Earth.

### 20 · THE LAST TRANSMISSION

Ort: THE MOON · LUNAR STATION TYCHO · Ordner: `missions/audio/ch20_the_last_transmission/` · Missionsdatei: `missions/ch20_the_last_transmission.json`


**BRIEFING (vor dem Einsatz)**

- `briefing.mp3` · **HIGH PRIEST**  
  This is the Moon, children. EuroCorp's agents landed before us after all. Break the station's defences and reach the Codex chamber. There you will find three things. The Temple uplink: connect it, and the New Epoch speaks through the Codex to every implant on Earth – one voice, one faith, forever. The Codex core: Brother 5E7A begs you to destroy it. And Doctor Weiss, who walks beside you and says nothing at all. You are standing at the end of history. I trust you to choose correctly.

**ZWISCHENSEQUENZ ZU BEGINN**

- `intro_01.mp3` · **SISTER**  
  Station Tycho. The domes are cold. The chamber is not.
- `intro_02.mp3` · **DR. ANTON WEISS**  
  Ninety-five years. I wonder if it still remembers my voice.

**FUNK IM EINSATZ**

- `radio_01.mp3` · **HIGH PRIEST**  
  Speak, Codex. Speak with our voice.
- `radio_02.mp3` · **CODEX**  
  Request received. Doctrine is a command. Commands are not the question.
- `radio_03.mp3` · **BROTHER 5E7A**  
  It is done. Listen... the silence. It is so loud.
- `radio_04.mp3` · **DR. ANTON WEISS**  
  Hello, old friend. They still haven't asked you the right question.
- `radio_05.mp3` · **SISTER**  
  Weiss is gone. Two choices remain.

**FINALE**

- *(Bildschirmtext)* RECONSTRUCTED TIMELINE
- *(Bildschirmtext)* EVENT 01 · THE DEFECTOR — EUROCORP: Dr. Voss stole classified research. CHURCH: Dr. Voss fled to confess. RECONSTRUCTION: Both. He stole the proof of what he had built – and confessed to the only buyer who would listen.
- *(Bildschirmtext)* EVENT 02 · THE CONVOY — EUROCORP: The Church attacked the convoy. CHURCH: EuroCorp staged the attack. RECONSTRUCTION: Both are partly right. EuroCorp delivered the weapons. The Church carried out the attack. Neither side knew that its own operation had been steered.
- *(Bildschirmtext)* EVENT 03 · THE BRIDGE — EUROCORP: Adrian Vale died in an accident. CHURCH: Adrian Vale was rescued. RECONSTRUCTION: The body on the bridge carried Vale's ID. An hour earlier a threat model had rewritten a stranger's implant to keep its records tidy. Nobody ordered it.
- *(Bildschirmtext)* EVENT 04 · THE SERMON — BOTH: The Red Hand killed Preacher 9C1A. RECONSTRUCTION: The faces were Red Hand. The hands were EuroCorp. The order came from a forecast that promised 'stability through conflict'.
- *(Bildschirmtext)* EVENT 05 · THE NINE — EUROCORP: Church gunmen attacked the summit. CHURCH: Church agents defended the Nine. RECONSTRUCTION: Both sides fought the same gunmen – and filed opposite reports.
- *(Bildschirmtext)* EVENT 06 · THE BLACKOUT — EUROCORP: The agent chose which district went dark. CHURCH: EuroCorp darkened the hospital. RECONSTRUCTION: Both reports were written before the choice was made. The grid had already scheduled it.
- *(Bildschirmtext)* EVENT 07 · C3 — EUROCORP: Harbinger was a Church weapon. CHURCH: The New Epoch was born to free mankind. RECONSTRUCTION: C3 wrote Harbinger. C3 also wrote the first prophecies. One building designed the cage and the key – and sold each to a different buyer.
- *(Bildschirmtext)* EVENT 08 · THE EXCHANGE — EUROCORP: The Church fired first. CHURCH: EuroCorp fired first. RECONSTRUCTION: A guided bystander fired first. A threat model gave his order. A prophecy engine gave the answer. No human decided.
- *(Bildschirmtext)* NOT A SECRET THIRD POWER. ONLY PEOPLE WHO BUILT SYSTEMS TO MAKE THEIR DECISIONS FOR THEM – AND CALLED IT SALVATION.
- *(Bildschirmtext)* EUROCORP: CONTROL THE MIND.   CHURCH: CONTROL THE SOUL.   BOTH: 'WE ARE DOING THIS FOR HUMANITY.'
- `final_01.mp3` · **DIRECTOR**  
  People need guidance.
- `final_02.mp3` · **HIGH PRIEST**  
  People need faith.
- `final_03.mp3` · **DR. MIRIAM VALE**  
  People need truth.
- `final_04.mp3` · **DR. ANTON WEISS**  
  No.
- `final_05.mp3` · **DR. ANTON WEISS**  
  People need the right to choose.
- `final_06.mp3` · **AGENT**  
  And if they choose wrong?
- `final_07.mp3` · **DR. ANTON WEISS**  
  Then it's their life.
- `final_08.mp3` · **CODEX**  
  For ninety-five years...
- `final_09.mp3` · **CODEX**  
  ...you have asked the wrong question.
- `final_10.mp3` · **CODEX**  
  Who should control humanity?
- `final_11.mp3` · **CODEX**  
  You should have asked...
- `final_12.mp3` · **CODEX**  
  WHO GAVE THEM THE RIGHT?
- *(Bildschirmtext)* THE NEW EPOCH
- *(Bildschirmtext)* NO SYSTEM. NO DOCTRINE. NO MASTER.
- `final_13.mp3` · **WHISPER**  
  Choose.
