/*
    VCC Squad Dialogue & Morale System - CLEAN VERSION
    Handles: All nearby friendly/allied AI groups.
*/

if (!hasInterface) exitWith {};

diag_log "VCC DEBUG: Squad Dialogue System Initializing...";

// --- 1. CONFIGURATION ---
VCC_MORALE_LOW = 0.35;
VCC_MORALE_HIGH = 0.75;

// --- 2. DIALOGUE DATABASE ---
VCC_diagCombatHigh = ["Keep the pressure on!", "Moving up, cover me!", "Targets down, keep pushing!", "They can't handle this!"];
VCC_diagCombatMed  = ["Contact! Returning fire!", "Taking fire, eyes open!", "Engaging targets!", "Watch your sectors!"];
VCC_diagCombatLow  = ["We're getting pinned down!", "Frag out! Get back!", "I need cover! NOW!", "They're everywhere!"];

VCC_diagQuietHigh  = ["Area seems clear for now.", "Good work back there.", "Keep your head on a swivel.", "Professional work, team house."];
VCC_diagQuietMed   = ["Too quiet for my liking.", "Stay sharp, it's not over.", "Checking corners.", "Anyone see anything?"];
VCC_diagQuietLow   = ["We shouldn't be here.", "They're watching us from the windows.", "I hate this city.", "Every window is a barrel. I can feel it."];

VCC_diagSuspicious = ["Look at that guy... he's been following us for two blocks.", "Something's wrong with these locals.", "Watch that group on the corner.", "Boss, I don't like the way they're staring at us."];

// --- 3. CORE FUNCTIONS ---

VCC_fnc_getSquadMorale = {
    params ["_grp"];
    if (isNil "_grp" || {isNull _grp}) exitWith { 0.5 };
    
    private _heat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", 0.5];
    private _baseMorale = 1 - _heat;
    
    private _units = units _grp;
    private _totalCount = count _units;
    private _aliveCount = {alive _x} count _units;
    
    private _casualtyPenalty = if (_totalCount > 0) then {_aliveCount / _totalCount} else {1};
    (_baseMorale * _casualtyPenalty)
};

VCC_fnc_squadSpeak = {
    params ["_textPool", "_grp"];
    if (isNil "_grp" || {isNull _grp}) exitWith {};

    private _candidates = units _grp select { alive _x && !isPlayer _x };
    if (count _candidates > 0) then {
        private _speaker = selectRandom _candidates;
        _speaker sideChat (selectRandom _textPool);
    };
};

// Hook for the Strike System (e.g. from civilanSpawn)
VCC_fnc_triggerSuspiciousDialogue = {
    params ["_grp"];
    if (random 1 < 0.33) then {
        [VCC_diagSuspicious, _grp] call VCC_fnc_squadSpeak;
    };
};

// --- 4. THE ONLY MAIN LOOP ---

[] spawn {
    while {true} do {
        if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {};
        // 1. Find all friendly groups within 500m
        private _nearbyGrps = allGroups select {
            private _ldr = leader _x;
            !isNull _ldr && 
            {alive _ldr} && 
            {side _x == side player || [side player, side _x] call BIS_fnc_sideIsFriendly} &&
            {_ldr distance player < 500}
        };

        // 2. Process each group
        {
            private _grp = _x;
            private _morale = [_grp] call VCC_fnc_getSquadMorale;
            private _inCombat = (behaviour (leader _grp) == "COMBAT");

            // 20% chance to speak every loop to avoid chat spam
            if (random 1 < 0.2) then {
                if (_inCombat) then {
                    private _pool = VCC_diagCombatMed;
                    if (_morale > VCC_MORALE_HIGH) then { _pool = VCC_diagCombatHigh; };
                    if (_morale < VCC_MORALE_LOW) then { _pool = VCC_diagCombatLow; };
                    [_pool, _grp] call VCC_fnc_squadSpeak;
                } else {
                    private _pool = VCC_diagQuietMed;
                    if (_morale > VCC_MORALE_HIGH) then { _pool = VCC_diagQuietHigh; };
                    if (_morale < VCC_MORALE_LOW) then { _pool = VCC_diagQuietLow; };
                    [_pool, _grp] call VCC_fnc_squadSpeak;
                };
            };
        } forEach _nearbyGrps;

        // Sleep between dialogue checks (adjust for more or less chatter)
        sleep (45 + random 45); 
    };
};

VCC_SQUAD_CAN_SPEAK = true;