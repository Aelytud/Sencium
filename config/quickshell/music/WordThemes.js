.pragma library

// Keep whole-word matches cheap. Build the index once for all lyric delegates.
// Variants that would be ambiguous as stems are deliberately listed separately.
const vocabulary = {
    wave: "wave waves ocean oceans sea seas water tide tides river rivers lake shore beach coast underwater deep deeper swim swimming dive diving drown drowning flood drifting float floating fluss flüsse meer meere wasser welle wellen ozean strand küste seeufer ufer flut tief tiefer tauchen schwimmen ertrinken schweben",
    flight: "fly flying flew flown flight wings wing bird birds soar soaring skies sky clouds cloud feather feathers fliegen fliege flieg fliegst fliegt geflogen flügel vogel vögel himmel wolke wolken feder",
    time: "time times clock clocks hour hours seconds second minute minutes forever yesterday tomorrow today tonight midnight moment moments past future lately early late lifetime someday zeit zeiten uhr stunde stunden sekunde sekunden minuten gestern morgen heute mitternacht augenblick zukunft vergangenheit spät früh irgendwann",
    love: "love loves loving loved lover lovers lovely loveless heart hearts sweetheart babe baby babies darling honey romance romantic amour liebe lieben lieb liebevoll liebes liebst liebt geliebt herz herzen schatz liebling verliebt verlieben verliebe",
    fire: "fire fires flame flames burn burns burned burnt burning heat hot hotter spark sparks wildfire gasoline ashes ash smoke blaze blazing sommer summer feuer flamme flammen brennen brenne brenn brennst brennt verbrannt hitze heiß heisser funken asche rauch",
    rain: "rain rains raining rainy tears teardrops cry cries cried crying sob weep weeping sad sadness regen regnet regnen nass träne tränen wein weine weinen weinst weint geweint traurig trauer",
    stars: "star stars starlight starry shooting galaxy galaxies universe space cosmic comet dust night nights nighttime stern sterne sternen sternenhimmel sternschnuppe universum weltraum nacht nächte nachts",
    beat: "dance dances danced dancing dancer dancers music song songs melody melodies sound sounds rhythm beat beats bass drum drums guitar piano groove club party dj radio tanz tanze tanzt tanzen musik lied lieder melodie klang takt rhythmus trommel gitarren feiern feier",
    echo: "echo echoes never always gone ghosts memories memory remember remembered forget forgotten forgot missing miss missed missin immer niemals nie weg vorbei erinnerung erinnerungen erinnere erinnern vergessen vergiss vergessenheit vermiss vermisse vermissen fehlt fehlst",
    break: "break breaks breaking broken broke heartbreak heartbroken shattered shatter pieces crack cracks cracked damage hurt hurts hurting pain painful scars scar bruise bruises fight fighting war kaputt brich bricht brechen zerbrechen zerbricht zerbrochen gebrochen scherben stücke schmerz schmerzen weh verletzt narben kampf kämpfen krieg",
    eyes: "eye eyes look looks looking looked see sees seeing seen saw watch watching stare staring gaze blind vision face faces mirror reflection augen auge blick blicke schauen schau schaust schaut guck gucken sieh sehe sehen siehst sieht gesehen sah gesicht spiegel",
    voice: "voice voices say says said saying tell tells told telling speak speaks speaking spoke spoken sing sings singing sang hear hearing heard shout scream screaming talk talking words word listen laut stimme stimmen sag sage sagen sagst sagt gesagt erzähl erzählen sprich sprechen singen singt hören höre hör hörst gehört schrei schreien reden rede worte wort",
    hush: "quiet silence silent whisper whispers whispering softly soft hush peace calm stillness asleep leise stille still schweigen schweigt flüster flüstern flüstert ruhe ruhig frieden sanft",
    bolt: "lightning thunder thunderstorm storm storms electric electricity shock voltage power energy charged flash flashes crash wild rage blitz blitze donner sturm gewitter strom energie kraft elektrisiert knall",
    wind: "wind winds breeze air breath breathe breathing breathless blow blowing hurricane tornado soul luft atem atmen atme atmest atemlos weht wehen brise orkan seele",
    fall: "fall falls falling fallen fell down drop drops dropping dropped low lower gravity sink sinking bottom stürzen sturz fallend falle fällst fällt gefallen runter unten boden sinken sinke schwerkraft",
    rise: "rise rises rising up above higher high highest climb climbing top mountain mountains hills lift lifted lifting height oben hoch höher aufwärts aufstehen aufstehn stehauf steige steigen steigt berg berge gipfel",
    speed: "run runs running ran fast faster speed drive drives driving drove ride rides riding road roads car cars train chase chasing miles race racing hurry rush walk walking steps lauf laufe laufen läufst läuft renn renne rennen rennt schnell schneller fahr fahre fahren fährst fährt auto zug kilometer meilen wegfahren gehen geh gehe geht gehst schritte",
    stay: "stay stays staying stayed wait waits waiting waited stop stops stopped hold holds holding held pause slow slowly patience stand standing bleib bleibe bleiben bleibst bleibt geblieben wart warte warten wartest wartet stopp halt halte halten hält hältst langsam geduld stehen steh stehst steht",
    away: "away far distance distant leave leaves leaving left goodbye bye farewell escape disappear disappearing vanish vanishin letting loslassen fort weit weiter ferne fern entfernung weggehen verlasse verlassen verlässt tschüss abschied flucht fliehen verschwinden verschwindet",
    back: "back return returns returning returned again rewind repeat replay restart twice zurück zurückkommen wieder nochmal nochmals erneut zurückdrehen wiederholen",
    touch: "touch touched touching kiss kisses kissed kissing hands hand lips mouth skin arms hug embrace close closer together beside near body bodies yours mine berührung berühren berühr küss küsse küssen küsst geküsst kuss lippen mund haut hände arm arme nähe näher zusammen gemeinsam körper dein deine deiner mein meine meiner",
    alone: "alone lonely loneliness empty emptiness nobody nothing nowhere only single apart without allein alleine einsam einsamkeit leer leere niemand keiner nichts nirgendwo einzig einzige getrennt ohne",
    dream: "dream dreams dreaming dreamed dreamt sleep sleeping slept pillow fantasy fairytale magic magical wonder paradise traum träume träum träumen träumt geträumt schlaf schlafe schlafen schläfst schläft kissen fantasie märchen magie zauber paradies",
    moon: "moon moonlight lunar moonshine luna satellite satellites planets planet mars eclipse orbit mond mondlicht vollmond mondschein satellit finsternis",
    sun: "sun sunny sunlight sunshine light lights bright brighter brightest shine shining shines glow glowing golden neon dawn daylight day days morning sunrise sunset sonne sonnenschein sonnenlicht licht lichter heller schein scheinen scheint strahl strahlen leuchten leuchtet glühen glüht tag tage tageslicht sonnenaufgang sonnenuntergang",
    shadow: "shadow shadows dark darkness darker black fade fading faded ghost mist fog haze blurry dusted schatten dunkel dunkle dunklen dunkelheit schwarz verschwommen nebel verblasst verblassen geist",
    snow: "snow snowing snowflakes winter cold colder coldest ice icy freeze freezing frozen frost december schnee schneit schneeflocken kalt kälte kälter eis eisig frieren gefroren dezember",
    flower: "flower flowers rose roses bloom blooming grow growing garden tree trees leaf spring cherry blossom petals roots blume blumen rosen blüte blüten blühen blüht wachsen wächst garten baum bäume frühling blätter wurzeln",
    city: "city cities town streets street downtown hometown crowd crowds people skyline brooklyn london berlin paris tokyo york stadt städte strasse strassen leuten leute menschen dorf häuser",
    home: "home house door doors room window windows walls wall bed bedroom family mother father mama papa mom dad brother sister zuhause heim haus tür türen zimmer fenster wände wand bett familie mutter vater bruder schwester",
    crown: "king kings queen queens crown throne royal royalty prince princess empire hero heroes glory victory win winning champion könig königin krone thron prinz prinzessin helden sieg gewinnen gewinner",
    money: "money cash gold diamonds diamond rich dollars dollar million millions millionaire chains coins price expensive geld millionen milliardär reich scheine diamanten diamant münzen preis teuer",
    world: "world worlds earth globe around everywhere east west north south land lands ground welt erde überall osten westen norden süden länder",
    mind: "mind minds head brain thoughts thought think thinking know knows knowing knew known crazy insane madness dizzy confused reason kopf gedanken gedanke denk denke denkt denken gedacht weisst weiss wissen wusste verrückt wahnsinn verstand",
    color: "color colors colour colours blue blues purple pink yellow green red white silver grey gray rainbow violet orange farbe farben blau rot grün gelb lila rosa grau regenbogen bunt silber",
    free: "free freedom release chain cage prison locked lock key keys open opens opening frei freiheit befrei befreien kette ketten gefangen gefängnis schlüssel schloss offen öffne öffnen",
    chorus: "oh ooh oooh woah whoa hey yeah yea yay ah aha ahh la lalala na nanana uh huh mmm yo alright okay wow heyhey oho ja hallo ey ohje",
    search: "lost lose losing find found search searching way ways direction path where wrong right guide map sign signs verloren verlier verliere verlieren finde finden gefunden suche suchen suchst sucht richtung wegweiser wo zeichen",
    halo: "heaven heavenly angel angels god lord holy faith believe believing wish wishes wishing hope hoping pray prayers prayer blessing blessed gott engel heilig glauben glaube glaub glaubst wünsche wünschen wunsch hoffnung hoffe hoffen bete beten gebet",
    fear: "fear fears afraid scared scary nightmare nightmares monster monsters demon demons devil hell danger dangerous enemy enemies anxiety panic beast angst ängste fürchte fürchten albtraum alpträume dämon dämonen teufel hölle gefahr gefährlich feind panik",
    smile: "smile smiles smiling laugh laughing happy happiness joy fun beautiful beauty pretty sweet good better best nice lächeln lächle lächelt lachen lach lacht glücklich glück freude schön schöner süss gut besser beste",
    spin: "spin spinning turn turning turns turned round circle circles roll rolling wheel wheels twist twisted upside drehe dreh drehen dreht kreis kreise rund rad rollen verkehrt",
    phone: "phone telephone call calls calling called ring ringing message messages text texting online screen number signal line handy telefon anruf ruf rufen ruft angerufen klingelt nachricht nachrichten schreib schreiben schreibt nummer bildschirm",
    want: "want wants wanted wanna wanting need needs needed needing crave desire please give giving gimme take taking enough more everything will willst wollen wollte braucht brauche brauch brauchen sehnsucht verlangen bitte gib geben nimm nehmen genug mehr alles",
    truth: "truth true real really lies lie lying fake secret secrets hide hiding hidden show proof trust promise promises promised wahrheit wahr echt wirklich lüge lügen lügst geheimnis geheimnisse verstecken versteckt zeig zeigen vertrauen versprechen",
    life: "life lives live living lived alive heartbeat blood pulse beatin heartbeats died dying death dead forevermore leben lebe lebt lebendig herzschlag blut puls tot tod sterben stirbt",
    bounce: "jump jumping bounce shake shaking move moves moving loud louder clap hit hits boom bang kick push pushin pull floatin springe springen springt hüpf hüpfen schütteln beweg bewegen bewegung lauter klatsch schlag schlagen knallen"
}

function clean(token) {
    return token.toLowerCase().replace(/ß/g, "ss").replace(/^[^a-zà-öø-ÿ]+|[^a-zà-öø-ÿ]+$/g, "")
}

const index = Object.create(null)
for (const theme of Object.keys(vocabulary))
    for (const word of vocabulary[theme].split(" ")) index[clean(word)] = theme

function themeOf(token) {
    const word = clean(token)
    return index[word] || (word.length > 3 && word.endsWith("in") && index[word + "g"]) || ""
}

function family(theme) {
    switch (theme) {
    case "flight": case "wave": case "love": case "stars": case "touch": case "dream":
    case "moon": case "snow": case "flower": case "wind": case "halo": case "hush":
        return "serif"
    case "time": case "rain": case "echo": case "alone": case "city": case "search":
    case "phone": case "truth": case "life": case "shadow": case "world": case "mind":
        return "mono"
    default: return "poster"
    }
}

// A single strong type accent keeps the layout readable on a line with
// many matches. Every matched word still gets its own timed animation.
function match(words) {
    const themes = []
    let featured = -1
    for (let i = 0; i < words.length; i++) {
        const theme = themeOf(words[i].w)
        themes.push(theme)
        if (theme && (featured < 0 || words[i].w.length > words[featured].w.length))
            featured = i
    }
    return {themes, featured}
}

// Share the gap between neighbours. Even a rapid run of themed words only
// has two effects crossing at once. Seeking recomputes the envelope directly.
function strength(words, i, now) {
    const word = words[i]
    if (now < word.s) {
        const lead = i ? Math.min(0.26, (word.s - words[i-1].s)*0.42) : 0.26
        return lead > 0 ? Math.max(0, 1 - (word.s-now)/lead) : 0
    }
    if (now < word.e) return 1
    const tail = i+1 < words.length ? Math.min(0.68, (words[i+1].e-word.e)*0.55) : 0.68
    return tail > 0 ? Math.max(0, 1 - (now-word.e)/tail) : 0
}
