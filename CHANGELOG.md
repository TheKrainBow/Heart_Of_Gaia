[next]


[v1.5.1]
Fixes
• Online, once a knight has died and disappeared, the others no longer show random "Touché!" or die by themselves
• Online, arrows hit the knights and stick in them instead of going through, including those of the other players
• Arrows fly in a straight line from the bow to the point aimed at, without falling


[v1.5.0]
Heroes
• A shared health of 7 hearts shows at the top of the screen: when any hero is hit, the team loses a heart. With none left they all come back after 5 seconds

Enemies
• The Gardien draws most of the aggro: the four knights closest to him fight him, the others rush the Archer or the Barde. They cannot block: every strike on them lands

Compatibility
• Players and server must both update (the server sends the hearts and who each knight fights)



[v1.4.2]
Fixes
• The sound of a perfect parry is much softer: the pulses of the knights can be heard
• The life points of a knight are hidden by walls and trees
• Online, parries and arrows are forgiven more: a little kindness for everyone (0.04 s) plus the lag of the connection


[v1.4.1]
Fixes
• Online, knights no longer stop after their taunt: they run at you and attack again

Multiplayer
• Online, the knights bump into the trees, rocks and palisade like in a local game
• A player with a slow connection is forgiven: a parry or an arrow a little early or late (up to half their ping, at most 0.1 s) still counts as perfect, and a strike waits for the parry that is on its way

Compatibility
• Players and server must both update (the ping is sent to the server)


[v1.4.0]
Multiplayer
• The knights live on the server: in a room, everyone sees the same knights, doing the same thing at the same moment. Your parries and your arrows are sent to the server, which decides what they do: the Gardien never hurts a knight by himself, the Archer takes its life points when he shoots it stunned. A strike lands a very little later than the sword falls

Compatibility
• Players and server must both update: the knights are now simulated by the server

Enemies
• Enemies have 3 life points, shown above their head. The Archer takes one by shooting an arrow, aimed at that knight, during the stun that follows a series parried perfectly: only the moment of the shot counts, not where the arrow lands. At zero, the knight falls

Fixes
• A gold knight no longer freezes in its attack, and no other knight waits for a knight that does not strike

World
• Small rocks and stumps of the forest no longer block you: characters and enemies walk over them

Enemies
• Knights no longer walk through each other (they collide), and the four in fight mode spread evenly around the hero, farther away (3 m), so every attack can be seen coming
• Knights no longer wait for each other: one can pulse while another strikes, so the strikes follow without a pause (two strikes never meet)
• Every pattern starts on a drum: after a gold series, the next ones no longer drift by a sixteenth of a beat
• Blue and gold knights now strike the right number of times: blue p_p_a_a_, gold p_ppa_aa, purple p___a___ (p = red pulse with a blip, a = strike)
• Every strike of a series has its own parry: a perfect parry blocks it and frees the Gardien at once to parry the next one, at any pace
• The last strike of a series that was all parried perfectly rings with its own sound, and the knight is stunned


[v1.3.2]
Enemies
• Gold and blue knights join the purple ones, with their own patterns: purple strikes once, blue twice, gold three times
• Four knights stay in fight mode close to you and take turns to strike, the others circle around
• A series of strikes parried perfectly rings with its own sound on the last one, and the knight is stunned for a moment
• A strike you do not block hits the hero: Hit reaction, a push back and a red flash (no health yet)
• The knights' drum no longer saturates: only the two closest knights drum on a beat


[v1.3.1]
Enemies
• The drum now comes from the knights (3D, on every beat): the nearer, the louder, so you hear them coming
• Knights take turns: never two attacks at once, one after the other, a drum apart
• A knight rests one full drum between two attacks, and its eyes and blade stay red until the attack is done

Fixes
• A knight no longer swings at triple speed after running: its strike falls on the drum again

[v1.3.0]
World
• The gate of the village is open: a trail leads through the forest beyond it, to a clearing at its end

Enemies
• A knight warns with a red pulse of its glow on one drum, and strikes on the next
• The Gardien blocks perfectly by parrying as the sword falls: "Parfait!" and a flash of light, and the knight reels; "Trop tôt!" or "Trop tard!" otherwise
• Possessed skeleton knights guard the forest: they taunt a hero who comes close, run to it and swing their sword (no damage yet); their aura pulses purple with the drums


[v1.2.2]
Multiplayer
• A build run from the sources (the editor) can join a server of any version, to test against the live server

Compatibility
• The server must run v1.2.2 or later to accept such builds


[v1.2.1]
Multiplayer
• Two players of the same room can no longer have the same name (upper and lower case do not count): joining with a taken name is refused

Compatibility
• Players and server must both run v1.2.1: only the exact same version can join

[v1.2.0]
Launcher
• A Windows launcher installs the game, keeps it up to date and shows what changed in each version: download heart_of_gaia-launcher.exe from https://gaia.maagosti.fr/heart_of_gaia-launcher.exe
• Your settings live in %APPDATA%\.heart_of_gaia, shared by every version

Multiplayer
• Joining a server that runs another version tells you both versions right away, and to update with the launcher

Compatibility
• Players and server must run exactly the same version
• Settings saved by earlier versions are not carried over: set them again once

[v1.1.0]
Multiplayer
• If the server runs another version of the game, you get a message instead of an endless "Connexion au serveur…"
• Join a room shows the list of open rooms with their players and heroes, refreshed every few seconds: click one to join it
• The game connects to the game server by itself: there is no server address to type any more

Compatibility
• Players and server must both run v1.1.0 or later: older servers do not know the room list

[v1.0.0]
Multiplayer
• Create a room with the name you like, or join an existing one by its name; up to 3 players per room
• A game needs at least 2 players: one Gardien and one Archer. The village shows which heroes are still missing
• Choose your hero on the plaza: heroes already taken by others are dimmed under their player's name, and a list shows who chose what
• You see the other players in the village with their name above their head, their movement, jumps, attacks and arrows
• Rooms live on the game server (gaia.maagosti.fr), so nobody needs to open a port

Heroes
• Three heroes: Gardien (parry with a shield), Archer (aim and shoot arrows that stick into the scenery) and Barde (drum)
• Third person camera over the shoulder; right click to aim, mouse wheel to zoom
• Sprint, jump, dash, and a second jump in the air with a move of its own for each hero
• Steer in the air with the move keys, Quake style
• Walk up stairs and ledges without jumping

World
• A village with a plaza, houses, a drummers' stage and a campfire, surrounded by a dense forest
• Villagers walk around the village; talk to them with E
• Wind in the grass and the trees

Sounds
• Footsteps, jumps, landings, bow, shield, drum, campfire and a quiet drum beat in the background

Settings
• Graphics quality (shadows, terrain, heroes, level of detail) and volumes, kept between launches
• Your player name and the room name are remembered

Compatibility
• First version: players and server must run the same version
