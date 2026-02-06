/*
    added this stupid piece of shit to enable the FRAMES
*/

/*
    VCC_spawnArmy.sqf - Final Config-Matched Version
*/
if (!isServer) exitWith {};

params [["_EAST_GROUP_COUNT", 5], ["_WEST_GROUP_COUNT", 4]];

private _fnc_pulseSpawn = {
    params ["_markerPrefix", "_side", "_weightedGroups", "_groupsPerMarker"];
    
    private _markers = allMapMarkers select {([_markerPrefix, _x] call BIS_fnc_inString)};
    
    // Explicitly matching CfgGroups side folders
    private _sideStr = switch (_side) do {
        case east: {"East"};
        case west: {"West"};
        case resistance: {"Indep"};
        default {"East"};
    };

    // Setting Faction IDs based on your findings
    private _faction = if (_side == east) then {"OPF_F"} else {"BLU_F"};
    
    {
        private _markerPos = getMarkerPos _x;
        
        for "_i" from 1 to _groupsPerMarker do {
            // Loose SafePos to ensure we don't get "Roadblock" failures
            private _safePos = [_markerPos, 0, 100, 2, 0, 0.7, 0] call BIS_fnc_findSafePos;
            if (count _safePos < 3) then { _safePos = _markerPos; };

            private _groupCategory = selectRandomWeighted _weightedGroups; 
            
            // THE FIXED PATH
            private _cfgPath = configfile >> "CfgGroups" >> _sideStr >> _faction >> _groupCategory;

            if (isClass _cfgPath) then {
                private _subClasses = configProperties [_cfgPath, "isClass _x"];
                if (count _subClasses > 0) then {
                    private _groupToSpawn = selectRandom _subClasses;
                    
                    // Spawn the group
                    private _grp = [_safePos, _side, _groupToSpawn] call BIS_fnc_spawnGroup;
                    
                    // Post-spawn setup: Direction + Stasis
                    {
                        _x setDir (random 360);
                        _x enableSimulationGlobal false;
                        _x hideObjectGlobal true;
                        _x disableAI "ALL";
                    } forEach (units _grp);

                    // Register with your VCC System
                    if (isNil "VCC_TrackedGroups") then { VCC_TrackedGroups = []; };
                    VCC_TrackedGroups pushBackUnique _grp;
                    _grp setVariable ["VCC_LOD_State", "NONE", true];
                    _grp setVariable ["VCC_IsCached", true, true];
                    
                    diag_log format ["[VCC] Spawned: %1 at %2", _groupToSpawn, _safePos];
                } else {
                    diag_log format ["[VCC] ERROR: No units found in class %1", _cfgPath];
                };
            } else {
                diag_log format ["[VCC] ERROR: Path not found: %1", _cfgPath];
            };
            sleep 0.1; 
        };
    } forEach _markers;
};

// --- Execution ---
private _eastWeights = ["Infantry", 0.7, "Motorized", 0.2, "Mechanized", 0.1];
private _westWeights = ["Infantry", 0.8, "Motorized", 0.2];

// East Pulse
[ "East_Spawn_Units_", east, _eastWeights, _EAST_GROUP_COUNT ] spawn _fnc_pulseSpawn;

// West Pulse
[ "West_Spawn_Units_", west, _westWeights, _WEST_GROUP_COUNT ] spawn _fnc_pulseSpawn;