/*
    VCC_spawnArmy.sqf - Full Integrated Version with Reinforcement Loop
    Description: Spawns initial army into stasis and maintains unit counts over time.
*/
waitUntil { !isNil "VCC_fnc_registerGroup" };

if (!isServer) exitWith {};

// --- Configurable Parameters ---
params [
    ["_EAST_GROUP_COUNT", 1], // Groups PER East marker
    ["_WEST_GROUP_COUNT", 1], // Groups PER West marker
    ["_REINFORCE_INTERVAL", 300] // Seconds between reinforcement checks (5 mins)
];

// Initialize global tracker if not already present
if (isNil "VCC_TrackedGroups") then { VCC_TrackedGroups = []; };

VCC_fnc_pulseSpawn = {
    params ["_markerPrefix", "_side", "_weightedGroups", "_groupsPerMarker"];
    
    private _markers = allMapMarkers select {([_markerPrefix, _x] call BIS_fnc_inString)};
    private _sideStr = switch (_side) do {
        case east: {"East"};
        case west: {"West"};
        case resistance: {"Indep"};
        default {"East"};
    };

    private _faction = if (_side == east) then {"OPF_F"} else {"Guerilla"};
    
    {
        private _markerPos = getMarkerPos _x;
        
        for "_i" from 1 to _groupsPerMarker do {
            // Find a safe spot so they don't spawn inside trees/rocks
            private _spawnIterPos = [_markerPos, 0, 150, 5, 0, 0.7, 0] call BIS_fnc_findSafePos;
            if (count _spawnIterPos < 3) then { _spawnIterPos = _markerPos; };

            private _groupCategory = selectRandomWeighted _weightedGroups; 
            private _cfgPath = configfile >> "CfgGroups" >> _sideStr >> _faction >> _groupCategory;

            if (isClass _cfgPath) then {
                private _subClasses = configProperties [_cfgPath, "isClass _x"];
                if (count _subClasses > 0) then {
                    private _groupToSpawn = selectRandom _subClasses;
                    
                    // Actual Spawn
                    private _grp = [_spawnIterPos, _side, _groupToSpawn] call BIS_fnc_spawnGroup;
                    
                    {
                        _x setDir (random 360);
                        // Force position update to prevent 0,0,0 snapping
                        _x setPosATL _spawnIterPos; 
                        
                        // Start them in the "NONE" (Cached) state immediately
                        _x enableSimulationGlobal false;
                        _x hideObjectGlobal true;
                        _x disableAI "ALL";
                    } forEach (units _grp);

                    // Initialize VCC Variables
                    // Inside VCC_fnc_pulseSpawn loop in VCC_spawnArmy.sqf
                    [_grp] call VCC_fnc_registerGroup;
                    [_grp] spawn VCC_fnc_getDailyRoutine; // Add this line to give them their first A-Life task
                    
                    // Explicitly tell the system they are cached so the first loop doesn't freak out
                    _grp setVariable ["VCC_IsCached", true, true];
                    _grp setVariable ["VCC_LOD_State", "NONE", true];
                    
                    diag_log format ["[VCC] Spawned: %1 at %2", _groupToSpawn, _spawnIterPos];
                };
            };
            sleep 0.2; // Slight delay to stagger CPU load
        };
    } forEach _markers;
};

// --- Execution: Initial Surge ---
private _eastWeights = ["Infantry", 0.2, "Motorized", 0.4, "Mechanized", 0.5];
private _westWeights = ["Infantry", 0.8, "Motorized", 0.2];

// Initial Pulse
["East_Spawn_Units_", east, _eastWeights, _EAST_GROUP_COUNT] spawn VCC_fnc_pulseSpawn;
["West_Spawn_Units_", west, _westWeights, _WEST_GROUP_COUNT] spawn VCC_fnc_pulseSpawn;


// --- Execution: Reinforcement Manager ---
[_EAST_GROUP_COUNT, _WEST_GROUP_COUNT, _eastWeights, _westWeights, VCC_fnc_pulseSpawn, _REINFORCE_INTERVAL] spawn {
    params ["_targetEastPerMarker", "_targetWestPerMarker", "_eWeights", "_wWeights", "_spawnFnc", "_delay"];
    
    // Calculate total desired groups based on number of markers
    private _eastMarkerCount = count (allMapMarkers select {("East_Spawn_Units_" in _x)});
    private _westMarkerCount = count (allMapMarkers select {("West_Spawn_Units_" in _x)});
    
    private _totalDesiredEast = _targetEastPerMarker * _eastMarkerCount;
    private _totalDesiredWest = _targetWestPerMarker * _westMarkerCount;

    while {true} do {
        sleep _delay;

        // 1. Cleanup tracker (Remove null or dead groups)
        VCC_TrackedGroups = VCC_TrackedGroups select { !isNull _x && {count (units _x) > 0} };
        
        // 2. Count current alive groups
        private _currentEast = { side _x == east } count VCC_TrackedGroups;
        private _currentWest = { side _x == west } count VCC_TrackedGroups;

        // 3. Reinforce East
        if (_currentEast < _totalDesiredEast) then {
            private _diff = _totalDesiredEast - _currentEast;
            // Distribute reinforcements: we send "1" to the pulse function for every group missing
            // This will spread them across the markers naturally
            diag_log format ["[VCC] Reinforcement: East needs %1 more groups.", _diff];
            ["East_Spawn_Units_", east, _eWeights, 1] spawn _spawnFnc; 
        };

        // 4. Reinforce West
        if (_currentWest < _totalDesiredWest) then {
            private _diff = _totalDesiredWest - _currentWest;
            diag_log format ["[VCC] Reinforcement: West needs %1 more groups.", _diff];
            ["West_Spawn_Units_", west, _wWeights, 1] spawn _spawnFnc;
        };
    };
};