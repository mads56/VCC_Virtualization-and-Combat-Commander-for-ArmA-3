VCC: Virtualized Combat Commander
"The Ultimate Eurojank Sandbox Framework"
VCC is a plug-and-play persistence and AI commander framework for Arma 3. It transforms any terrain into a living, breathing warzone using a hybrid LOD system, dynamic mission generation, and a strategic AI commander that manages everything from off-duty routines to FOB construction.
🚀 Quick Start (Plug & Play)
The framework is entirely marker-driven. Place these markers in the 2D/3D Editor to initialize the world:
1. The Frontline (Spawning)
    • Marker Prefix: East_Spawn_Units_ or West_Spawn_Units_
    • Effect: Automatically spawns weighted groups (Infantry, Motorized, Mechanized).
    • Execution: Handled via init.sqf calling VCC_spawnArmy.sqf.
2. Strategic Objectives (The War)
    • Marker Type: mil_objective
    • Colors: ColorGreen (Independent), ColorRed (East), ColorBlue (West).
    • Effect: These are capture points. If ColorGreen, VCC_StaticDefenses.sqf will spawn MG nests and technicals to defend them.
3. A-Life Hubs (The Social Scene)
    • Marker Prefix: town_big_, town_small_, FOB_, or main_base_
    • Effect: Soldiers use these as destinations for A-Life Routines. They will drive to these markers, park, strip their gear, and "hit the town" when off-duty.
4. No-Go Zones
    • Marker Names: marker_base_1, marker_no_civs
    • Effect: Civilians will not spawn or wander into these areas (configured in VCC_civilianSpawn.sqf).
🧠 Key Systems
🏘️ Civilian Radicalization & Hideouts
    • Innocent to Insurgent: Civilians spawn dynamically near players. Based on the Global Heat (Hearts and Minds), they may act as Spotters (reporting your position) or Sleeper Agents (pulling a weapon when you aren't looking).
    • Urban Hideouts: VCC_hideoutSystem.sqf creates dynamic caches inside city buildings. Destroying these reduces insurgent influence.
🍺 A-Life & Routines (VCC_alife_routines.sqf)
Units are not robots. When not in combat:
    • Downtime: Units move to designated towns/FOBs.
    • Immersion: They store their primary weapons and backpacks in a "Saved Gear" variable and walk around in fatigue uniforms.
    • Alert State: If combat breaks out, the unitArmUp function restores their gear instantly.
🛡️ Unified Combat System (UCS)
The "Brain" (VCC_unifiedCombatSystem.sqf) manages a Triple-Layer LOD:
    • FULL SIM (< 800m): Tactile combat.
    • LOD (800m - 2000m): Simplified simulation.
    • VIRTUAL (> 2000m): Cached units. Combat is calculated mathematically, but you'll still see "Virtual Tracers" in the distance.
🛠️ Important Configuration
File	Purpose
VCC_config.sqf	DO NOT REMOVE. Even though it's deprecated, it contains legacy pointers that keep the engine from exploding.
VCC_civilianSpawn.sqf	Adjust VCC_INITIAL_HEAT and VCC_PENALTY_CIV_KILL here to balance the insurgency.
VCC_alife_routines.sqf	Set your DOWNTIME_START and DOWNTIME_END (24hr clock) for soldier schedules.
⚠️ The "Eurojank" Disclaimer
VCC thrives on "Good Enough" logic. If a soldier gets stuck in a wall while trying to go to the pub, or if an AI commander builds a FOB in a swamp—that's the simulation working as intended.
Requirements:
    • Server-side execution (isServer)
    • VCC_TrackedGroups global array
    • A high tolerance for "Wait, why is that tank in a house?"

VCC: Virtualized Combat Commander - Feature List
VCC is a lightweight, marker-based framework designed to provide a persistent, living battlefield with high performance. It handles everything from individual soldier routines to map-wide strategic AI.
1. Unified Combat System (UCS) & Performance
    • Triple-Layer LOD Simulation:
        ◦ Full Simulation (<800m): High-fidelity AI behavior for immediate engagements.
        ◦ LOD Simulation (800m - 2000m): Stripped-back AI processing to maintain server frames.
        ◦ Virtual Caching (>2000m): Units are removed from the world and processed mathematically ("Virtual Combat").
    • Virtual Tracers: Distant "virtual" battles generate visual tracers so the horizon always looks like a warzone.
    • Automatic Clean-up: Aggressive deletion of dead units and abandoned "jank" to prevent long-term save-file bloat.
2. A-Life: The Living World
    • Off-Duty Routines: Soldiers aren't always in "combat mode." During downtime, units will:
        ◦ Drive to local towns or FOBs.
        ◦ Park vehicles and dismiss themselves from formation.
        ◦ Gear Stripping: Units physically remove backpacks and primary weapons (storing them in vehicle cargo or unit variables) to walk around in fatigue uniforms.
    • Reactive Arming: If a unit hears gunfire or enters a "COMBAT" behavior state, they instantly re-equip their saved gear and rejoin the fight.
    • Dynamic Schedules: Configurable day/night cycles for when soldiers "hit the town" vs. when they man the frontlines.
3. Asymmetric Warfare & Civilians
    • Hearts and Minds (Global Heat): A persistent "Heat" variable tracks how much the local population hates the occupying force.
    • Radicalization System:
        ◦ Spotters: Civilians who shadow player groups and report positions to the insurgent commander.
        ◦ Sleeper Agents: Civilians who act innocent until players are close/distracted, at which point they pull hidden weapons.
    • Urban Hideouts: Dynamic caches spawned inside random city buildings that serve as spawn points for insurgent harassment teams.
    • Civilian Riots: High "Heat" levels trigger localized civil unrest and protests.
4. Strategic AI Commander (OPCOM)
    • Marker-Based Expansion: AI commanders automatically recognize mil_objective markers.
    • Dynamic FOB System:
        ◦ AI will identify "safe" areas (away from enemy clusters) to deploy Forward Operating Bases.
        ◦ Player Logistics: Players can use supply trucks to deploy their own FOBs, enabling local recruitment and asset requests.
    • Sector Dominance: AI manages the distribution of forces across captured sectors, ensuring no objective is left completely undefended.
    • Static Defenses: Automatic garrisoning of MG nests and technicals at green-zone objectives.
5. Tactical Support & Dialogue
    • Contextual Squad Dialogue: AI squads "chat" in side-channel based on their current morale and combat status (e.g., "I hate this city... every window is a barrel").
    • Integrated Support Comms:
        ◦ Arty/CAS: Probability-based support calls for AI groups.
        ◦ Logistics: Advanced helicopter transport logic that handles "Taxi" requests, RTB, and refueling.
    • Map Tracking: Real-time map icons for all tracked groups (Side-colored NATO icons).
6. Mission Generator
    • Side-Specific Tasks: * Conventionals: Clear Hideouts, Medical Aid, Riot Control, Search & Seizure.
        ◦ Insurgents: Plant IEDs, Defend Caches.
    • Task Lifecycle: Automatically handles task creation, markers, and cleanup upon completion or failure.



VCC Technical Documentation
"Marker-Based Configuration & Variable Logic"
This document serves as the implementation guide for mission creators using the VCC Framework. By following the naming conventions below, the framework will automatically initialize the battlefield.
📍 Marker Conventions
The framework scans the map for specific marker strings to determine where units live, where they fight, and where they relax.
1. Strategic Objectives
    • Format: Any marker named with mil_objective in the string (e.g., mil_objective_town_1).
    • Colors:
        ◦ ColorBlue: West (BLUFOR) controlled.
        ◦ ColorRed: East (OPFOR) controlled.
        ◦ ColorGreen: Independent (Insurgent) controlled.
    • Function: VCC tracks these for sector dominance. If a marker is ColorGreen, VCC_StaticDefenses.sqf will automatically spawn MG nests and technical patrols to defend it.
2. Force Generation (Spawning)
    • Format: East_Spawn_Units_ or West_Spawn_Units_.
    • Function: VCC_spawnArmy.sqf uses these as anchors. It spawns groups within a 100m "safe radius" of these markers.
3. A-Life Hubs (Downtime Destinations)
    • Format: Any marker containing town_big_, town_small_, FOB_, or main_base_.
    • Function: When VCC_ALIFE_DOWNTIME_START (Default: 20:00) hits, off-duty units will pathfind to these markers to "hit the town" and strip gear.

⚙️ Core Variables & Tuning
Simulation & Performance
Variable	Default	Description
VCC_CACHE_DISTANCE	2000	Units outside this range are "Virtual" (no 3D model).
VCC_FORCED_SIM_DISTANCE	800	Units inside this range are fully simulated.
VCC_CHECK_INTERVAL	4	Frequency (seconds) of the Strategic Loop.
Asymmetric Warfare & Civilians
Variable	Default	Description
VCC_INITIAL_HEAT	0.3	Starting level of civilian hostility (0.0 to 1.0).
VCC_PENALTY_CIV_KILL	0.1	Heat increase per civilian casualty.
VCC_SPOTTER_CHANCE	0.15	Chance a civilian acts as an informant/spotter.
VCC_HIDEOUT_OBJECT	"Box_Syndie_Ammo_F"	The physical object representing an insurgent cache.
Logistics & Assets (OPFOR Edition)
Defined in VCC_miscFunctions.sqf:
    • VCC_APC_CLASS: "O_APC_Wheeled_02_rcws_v2_F"
    • VCC_TANK_CLASS: "O_MBT_02_cannon_F"
    • VCC_HELI_CLASS: "O_Heli_Light_02_unarmed_F"
    • VCC_SUPPLY_CRATE: "O_CargoNet_01_ammo_F"
📜 Mission Generator Tasks
The generator (VCC_missionGenerator.sqf) automatically rolls for tasks based on Side:
Conventional (West/East):
    • clearHideout: Search city for the VCC_HIDEOUT_OBJECT.
    • searchSeizure: Establish presence in a town for VCC_CFG_SEARCH_TIME.
    • civilUnrest: Disperse civilian crowds in high-heat areas.
    • medicalAid: Defend a medical drop-off point.
Insurgent (Resistance):
    • plantIED: Move to a high-traffic road and deploy an explosive.
    • defendCache: Protect a supply cache from incoming conventional patrols.
💬 Morale & Dialogue
The VCC_squadDialogue.sqf system uses a 0.0 to 1.0 scale:
    • Low Morale (<0.35): AI complains about the war, expresses fear, and requests more cover.
    • High Morale (>0.75): AI is aggressive, shouts encouragement, and calls for pushes.
    • Suspicious: Triggered when the "Informant" system detects a civilian spotter following the squad.
🛠️ Function API (Scripting)
Management
    • [_group] spawn VCC_fnc_unitDismiss; -> Forces gear-stripping and town routines.
    • [_group] spawn VCC_fnc_unitArmUp; -> Emergency re-arm (instantly equips saved primary/backpack).
Support
    • [_pos, _side, _requester] spawn VCC_fnc_callArty; -> 6-shell barrage.
    • [_pos, _side, _reqGrp, _dest] spawn VCC_fnc_requestTransport; -> Heli pickup/drop-off.
Spawnable Functions
    • VCC_fnc_spawnAILogisticsConvoy;


🧪 Legacy Support
VCC_config.sqf: Essential for dialogue arrays and fallback classnames. DO NOT DELETE.
