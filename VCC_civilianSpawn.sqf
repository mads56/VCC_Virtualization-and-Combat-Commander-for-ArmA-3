/*
    VCC Civilian Spawn System - "Asymmetric Warfare" Edition
    Integrated with VCC Strategic Loop (Commander Logic)
    Features: Spotters, Dynamic Heat, IED placement, and Strategic Registration.
*/

if (!isServer) exitWith {};

diag_log "VCC DEBUG: Urban Insurgency System Initializing and Linking to Strategic Loop...";

// --- 1. ENHANCED GLOBAL CONFIGURATION ---
// All "magic numbers" have been moved here for quick customization.

private _conf = [
    // --- Core System ---
    ["VCC_CIV_SPAWN_ENABLED", true],
    ["VCC_CIV_INTERVAL", 60],               // How often the main loop runs
    ["VCC_CIV_MAX_ACTIVE", 45],             // Total global limit for managed civilians
    ["VCC_INSURGENT_SIDE", resistance],
    ["VCC_INITIAL_HEAT", 0.3],              // Starting value for Hearts and Minds
    ["VCC_CIV_BLACKLIST_MARKERS", ["marker_base_1", "marker_no_civs"]],

    // --- Probabilities & Heat Scaling ---
    ["VCC_IED_CHANCE", 0.05],               // Base chance for IED (scaled by heat)
    ["VCC_SPOTTER_CHANCE", 0.15],           // Base chance for Spotter (scaled by heat)
    ["VCC_PENALTY_CIV_KILL", 0.1],          // Heat increase for killing civilian
    ["VCC_PENALTY_INS_KILL", 0.02],         // Heat increase for killing insurgent
    ["VCC_SPOTTER_HEAT_INC", 0.01],         // Heat increase when a spotter successfully reports

    // --- Unit Classes ---
    ["VCC_CIV_CLASSES", ["C_man_1", "C_man_p_beggar_F", "C_man_w_worker_F", "C_man_hunter_1_F"]],
    ["VCC_INSURGENT_CLASSES", ["I_G_Soldier_F", "I_G_Soldier_AR_F", "I_G_Soldier_GL_F", "I_G_Soldier_LAT_F"]],
    ["VCC_IED_CLASS", "IEDUrbanSmall_F"],
    ["VCC_IED_EXPLOSION_CLASS", "SmallSecondary"],

    // --- Distance & Spawn Settings ---
    ["VCC_SPAWN_DIST_MIN", 250],            // Min distance from player to spawn civs
    ["VCC_SPAWN_DIST_MAX", 500],            // Max distance from player to spawn civs
    ["VCC_AMBUSH_DIST_MIN", 150],           // Min distance for insurgent ambush spawn
    ["VCC_AMBUSH_DIST_MAX", 300],           // Max distance for insurgent ambush spawn
    ["VCC_CLEANUP_DIST", 1200],             // Distance at which civs are deleted
    ["VCC_PLAYER_PROXIMITY_LIMIT", 400],    // Radius to check for local civilian density
    
    // --- AI Logic & Timers ---
    ["VCC_SPOTTER_REPORT_DELAY", [5, 10]],  // [Min, Random] sleep before spotter reports
    ["VCC_SPOTTER_VIEW_DIST", 300],         // Max distance a spotter can "see" a player
    ["VCC_SPOTTER_VISIBILITY_REQ", 0.5],    // 0-1 threshold for checkVisibility
    ["VCC_IED_PLANT_DELAY", [60, 120]],     // [Min, Random] sleep before starting IED plant
    ["VCC_IED_TRIGGER_DIST", 4],            // Distance players must be to trigger IED
    ["VCC_PANIC_DIST", 100],                // Distance for FiredNear to trigger panic
    ["VCC_WAYPOINT_MIN_WAIT", 120],         // Min time before civ moves to new waypoint
    ["VCC_WAYPOINT_RAND_WAIT", 120]         // Random time added to waypoint wait
];

{
    if (isNil (_x select 0)) then { missionNamespace setVariable [_x select 0, _x select 1, true]; };
} forEach _conf;

// Ensure initial Heat/Hearts & Minds is set
if (isNil {missionNamespace getVariable "VCC_HEARTS_AND_MINDS"}) then {
    missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT, true];
};

// --- 2. THE ATMOSPHERE & THREAT FUNCTIONS ---

VCC_fnc_spotterLogic = {
    params ["_unit", "_targetPlayer"];
    if (_unit getVariable ["VCC_hasSpotted", false]) exitWith {};
    _unit setVariable ["VCC_hasSpotted", true];

    _unit playActionNow "PutDown"; 
    sleep ((VCC_SPOTTER_REPORT_DELAY # 0) + random (VCC_SPOTTER_REPORT_DELAY # 1));
    
    if (alive _unit && (_unit distance _targetPlayer < VCC_SPOTTER_VIEW_DIST)) then {
        private _h = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
        missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", (_h + VCC_SPOTTER_HEAT_INC) min 1, true];
        
        if (random 1 < _h) then {
            diag_log "VCC: Spotter reported position. Triggering Ambush.";
            [getPosATL _targetPlayer] spawn VCC_fnc_triggerAmbush;
        };
    };
};

VCC_fnc_plantIED = {
    params ["_unit"];
    private _road = (getPosATL _unit nearRoads 20) # 0;
    if (isNil "_road") exitWith {};
    
    _unit doMove (getPosATL _road);
    waitUntil {sleep 1; (_unit distance _road < 3) || !alive _unit};
    
    if (alive _unit) then {
        _unit playMove "AinvPknlMstpSnonWnonDnon_medic_1";
        sleep 5;
        private _ied = VCC_IED_CLASS createVehicle (getPosATL _unit);
        _ied setVariable ["VCC_IED_OWNER", _unit];
        [_ied] spawn {
            params ["_obj"];
            waitUntil {
                sleep 0.5;
                private _near = (allPlayers select { _x distance _obj < VCC_IED_TRIGGER_DIST });
                (count _near > 0) || !alive _obj
            };
            if (alive _obj) then {
                VCC_IED_EXPLOSION_CLASS createVehicle (getPosATL _obj);
                _obj setDamage 1;
            };
        };
    };
};

VCC_fnc_triggerAmbush = {
    params ["_playerPos"];
    private _spawnPos = [_playerPos, VCC_AMBUSH_DIST_MIN, VCC_AMBUSH_DIST_MAX, 5, 0, 20, 0] call BIS_fnc_findSafePos;
    private _grp = createGroup [VCC_INSURGENT_SIDE, true];
    
    for "_i" from 1 to (3 + floor random 3) do {
        private _u = _grp createUnit [selectRandom VCC_INSURGENT_CLASSES, _spawnPos, [], 10, "NONE"];
        _u setVariable ["VCC_spawnedByCoin", true, true];
    };
    
    if (!isNil "VCC_fnc_registerGroup") then {
        [_grp] call VCC_fnc_registerGroup;
        _grp setVariable ["VCC_Order", "MISSION", true]; 
    };
    
    _grp setBehaviour "STEALTH";
    private _wp = _grp addWaypoint [_playerPos, 50];
    _wp setWaypointType "SAD";
};

VCC_fnc_registerCivilian = {
    params ["_unit"];
    _unit setVariable ["VCC_spawnedByCoin", true, true];
    
    private _heat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
    
    if (random 1 < (VCC_SPOTTER_CHANCE + _heat)) then {
        [_unit] spawn {
            params ["_u"];
            waitUntil {
                sleep 5;
                private _p = allPlayers select { 
                    _x distance _u < VCC_SPOTTER_VIEW_DIST && 
                    [objNull, "VIEW"] checkVisibility [eyePos _u, eyePos _x] > VCC_SPOTTER_VISIBILITY_REQ 
                };
                (count _p > 0) || !alive _u
            };
            if (alive _u) then { [_u, _p # 0] spawn VCC_fnc_spotterLogic; };
        };
    };

    if (random 1 < (VCC_IED_CHANCE * _heat)) then {
        [_unit] spawn { 
            sleep ((VCC_IED_PLANT_DELAY # 0) + random (VCC_IED_PLANT_DELAY # 1)); 
            if (alive _this) then { [_this] call VCC_fnc_plantIED; }; 
        };
    };

    _unit addEventHandler ["FiredNear", {
        params ["_unit", "_shooter", "_dist"];
        if (_dist < VCC_PANIC_DIST) then {
            _unit setVariable ["VCC_isPanicking", true];
            _unit setSpeedMode "FULL";
            _unit move ([getPos _unit, 200, 400] call BIS_fnc_findSafePos);
        };
    }];

    _unit addEventHandler ["Killed", {
        params ["_unit", "_killer"];
        if (isPlayer _killer) then {
            private _currentHeat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
            private _penalty = if (side _unit == civilian) then { VCC_PENALTY_CIV_KILL } else { VCC_PENALTY_INS_KILL };
            missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", (_currentHeat + _penalty) min 1, true];
        };
    }];
};

// --- 3. MAIN LOOP ---
VCC_fnc_mainLoop = {
    while {VCC_CIV_SPAWN_ENABLED} do {
        private _managedUnits = allUnits select { (_x getVariable ["VCC_spawnedByCoin", false]) && alive _x };
        private _totalCount = count (_managedUnits select {side _x == civilian});
        private _heat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
        
        if (_totalCount < VCC_CIV_MAX_ACTIVE) then {
            {
                private _p = _x;
                private _nearCivs = _managedUnits select { side _x == civilian && _x distance _p < VCC_PLAYER_PROXIMITY_LIMIT };
                
                // Density logic based on Heat
                private _maxCivsHere = if (_heat > 0.8) then { 2 } else { 6 + (floor random 4) };
                
                if (count _nearCivs < _maxCivsHere) then {
                    private _spawnPos = [getPosATL _p, VCC_SPAWN_DIST_MIN, VCC_SPAWN_DIST_MAX, 3, 0, 20, 0] call BIS_fnc_findSafePos;
                    if !([_spawnPos] call VCC_fnc_isPosBlacklisted) then {
                        private _grp = createGroup civilian;
                        private _civ = _grp createUnit [selectRandom VCC_CIV_CLASSES, _spawnPos, [], 0, "NONE"];
                        [_civ] call VCC_fnc_registerCivilian;
                        
                        [_grp, _spawnPos] spawn {
                            params ["_g", "_pos"];
                            while {count units _g > 0} do {
                            if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {}; // MUST ADD THIS
                            private _wpPos = [_pos, 50, 200] call BIS_fnc_findSafePos;
                                _g addWaypoint [_wpPos, 0];
                                sleep (VCC_WAYPOINT_MIN_WAIT + random VCC_WAYPOINT_RAND_WAIT);
                                if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {};
                            };
                        };
                    };
                };
            } forEach allPlayers;
        };

        { 
            if (side _x == civilian && {_x distance (nearestObject [_x, "Man"]) > VCC_CLEANUP_DIST}) then { deleteVehicle _x; }; 
            if (!alive _x) then { deleteVehicle _x; };
        } forEach _managedUnits;
        
        sleep VCC_CIV_INTERVAL;
    };
};

VCC_fnc_isPosBlacklisted = {
    params ["_pos"];
    private _isBlacklisted = false;
    { if (_pos inArea _x) exitWith { _isBlacklisted = true }; } forEach VCC_CIV_BLACKLIST_MARKERS;
    _isBlacklisted
};

[] spawn VCC_fnc_mainLoop;
diag_log "VCC: Insurgency System Active. Global Heat: " + str(missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT]);