/*
    VCC Civilian Spawn System - "Asymmetric Warfare" Edition
    Full Integrated Version with Infinite Ambush Fix & Error Corrections
*/

if (!isServer) exitWith {};

diag_log "VCC DEBUG: Urban Insurgency System Initializing...";

// --- 1. CONFIGURATION ---
private _conf = [
    ["VCC_CIV_SPAWN_ENABLED", true],
    ["VCC_CIV_INTERVAL", 60],
    ["VCC_CIV_MAX_ACTIVE", 45],
    ["VCC_INSURGENT_SIDE", resistance],
    ["VCC_INITIAL_HEAT", 0.3],
    ["VCC_CIV_BLACKLIST_MARKERS", ["marker_base_1", "marker_no_civs"]],
    ["VCC_IED_CHANCE", 0.05],
    ["VCC_SPOTTER_CHANCE", 0.15],
    ["VCC_PENALTY_CIV_KILL", 0.1],
    ["VCC_PENALTY_INS_KILL", 0.02],
    ["VCC_SPOTTER_HEAT_INC", 0.01],
    ["VCC_CIV_CLASSES", ["C_man_1", "C_man_p_beggar_F", "C_man_w_worker_F", "C_man_hunter_1_F"]],
    ["VCC_INSURGENT_CLASSES", ["I_G_Soldier_F", "I_G_Soldier_AR_F", "I_G_Soldier_GL_F", "I_G_Soldier_LAT_F"]],
    ["VCC_IED_CLASS", "IEDUrbanSmall_F"],
    ["VCC_IED_EXPLOSION_CLASS", "SmallSecondary"],
    ["VCC_SPAWN_DIST_MIN", 250],
    ["VCC_SPAWN_DIST_MAX", 500],
    ["VCC_AMBUSH_DIST_MIN", 150],
    ["VCC_AMBUSH_DIST_MAX", 300],
    ["VCC_CLEANUP_DIST", 1200],
    ["VCC_PLAYER_PROXIMITY_LIMIT", 400],
    ["VCC_SPOTTER_REPORT_DELAY", [5, 10]],
    ["VCC_SPOTTER_VIEW_DIST", 300],
    ["VCC_SPOTTER_VISIBILITY_REQ", 0.5],
    ["VCC_IED_PLANT_DELAY", [60, 120]],
    ["VCC_IED_TRIGGER_DIST", 4],
    ["VCC_PANIC_DIST", 100],
    ["VCC_WAYPOINT_MIN_WAIT", 120],
    ["VCC_WAYPOINT_RAND_WAIT", 120],
    ["VCC_AMBUSH_COOLDOWN", 300], // New: 5 minute cooldown
    ["VCC_LAST_AMBUSH_TIME", -300]
];

{
    if (isNil (_x select 0)) then { missionNamespace setVariable [_x select 0, _x select 1, true]; };
} forEach _conf;

if (isNil {missionNamespace getVariable "VCC_HEARTS_AND_MINDS"}) then {
    missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT, true];
};

// --- 2. FUNCTIONS ---

VCC_fnc_spotterLogic = {
    params ["_unit", "_targetPlayer"];
    
    if (isNil "_targetPlayer" || {isNull _targetPlayer}) exitWith {}; 
    if (_unit getVariable ["VCC_hasSpotted", false]) exitWith {};
    
    // Check global cooldown
    if (time < (VCC_LAST_AMBUSH_TIME + VCC_AMBUSH_COOLDOWN)) exitWith {};

    _unit setVariable ["VCC_hasSpotted", true];
    _unit playActionNow "PutDown"; 
    sleep ((VCC_SPOTTER_REPORT_DELAY # 0) + random (VCC_SPOTTER_REPORT_DELAY # 1));
    
    if (alive _unit && {alive _targetPlayer} && {(_unit distance _targetPlayer < VCC_SPOTTER_VIEW_DIST)}) then {
        private _h = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
        missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", (_h + VCC_SPOTTER_HEAT_INC) min 1, true];
        
        // Re-check cooldown after sleep
        if (time > (VCC_LAST_AMBUSH_TIME + VCC_AMBUSH_COOLDOWN) && {random 1 < _h}) then {
            VCC_LAST_AMBUSH_TIME = time; publicVariable "VCC_LAST_AMBUSH_TIME";
            diag_log "VCC: Spotter successfully triggered Ambush.";
            [getPosATL _targetPlayer] spawn VCC_fnc_triggerAmbush;
        };
    };
};

VCC_fnc_plantIED = {
    params ["_unit"];
    private _road = (getPosATL _unit nearRoads 25) # 0;
    if (isNil "_road") exitWith {};
    
    _unit doMove (getPosATL _road);
    waitUntil {sleep 1; (_unit distance _road < 4) || !alive _unit};
    
    if (alive _unit) then {
        _unit playMove "AinvPknlMstpSnonWnonDnon_medic_1";
        sleep 5;
        if (!alive _unit) exitWith {};
        private _ied = VCC_IED_CLASS createVehicle (getPosATL _unit);
        [_ied] spawn {
            params ["_obj"];
            waitUntil {
                sleep 0.5;
                (count (allPlayers select { _x distance _obj < VCC_IED_TRIGGER_DIST }) > 0) || !alive _obj
            };
            if (alive _obj) then {
                VCC_IED_EXPLOSION_CLASS createVehicle (getPosATL _obj);
                deleteVehicle _obj;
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
        _u setVariable ["VCC_isInsurgent", true, true]; // Critical fix: tag them
    };
    
    _grp setBehaviour "STEALTH";
    private _wp = _grp addWaypoint [_playerPos, 30];
    _wp setWaypointType "SAD";
};

VCC_fnc_registerCivilian = {
    params ["_unit"];
    _unit setVariable ["VCC_spawnedByCoin", true, true];
    _unit setVariable ["VCC_isInsurgent", false, true];
    
    private _heat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
    
    // Spotter Thread
    if (random 1 < (VCC_SPOTTER_CHANCE + _heat)) then {
        [_unit] spawn {
            params ["_u"];
            private _target = objNull;
            waitUntil {
                sleep 5;
                if (!alive _u) exitWith {true};
                private _pList = allPlayers select { 
                    _x distance _u < VCC_SPOTTER_VIEW_DIST && 
                    {[objNull, "VIEW"] checkVisibility [eyePos _u, eyePos _x] > VCC_SPOTTER_VISIBILITY_REQ} 
                };
                if (count _pList > 0) then { _target = _pList # 0; true } else { false };
            };
            if (alive _u && !isNull _target) then { [_u, _target] spawn VCC_fnc_spotterLogic; };
        };
    };

    // IED Thread
    if (random 1 < (VCC_IED_CHANCE * _heat)) then {
        [_unit] spawn { 
            params ["_u"];
            sleep ((VCC_IED_PLANT_DELAY # 0) + random (VCC_IED_PLANT_DELAY # 1)); 
            if (alive _u) then { [_u] call VCC_fnc_plantIED; }; 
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
            private _h = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
            private _penalty = if (_unit getVariable ["VCC_isInsurgent", false]) then { VCC_PENALTY_INS_KILL } else { VCC_PENALTY_CIV_KILL };
            missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", (_h + _penalty) min 1, true];
        };
    }];
};

// --- 3. MAIN LOOP ---
VCC_fnc_mainLoop = {
    while {VCC_CIV_SPAWN_ENABLED} do {
        private _managedUnits = allUnits select { (_x getVariable ["VCC_spawnedByCoin", false]) && alive _x };
        private _civCount = count (_managedUnits select { !(_x getVariable ["VCC_isInsurgent", false]) });
        private _heat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", VCC_INITIAL_HEAT];
        
        if (_civCount < VCC_CIV_MAX_ACTIVE) then {
            {
                private _p = _x;
                private _nearCivs = _managedUnits select { !(_x getVariable ["VCC_isInsurgent", false]) && _x distance _p < VCC_PLAYER_PROXIMITY_LIMIT };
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
                                private _wpPos = [_pos, 50, 200] call BIS_fnc_findSafePos;
                                _g addWaypoint [_wpPos, 0];
                                sleep (VCC_WAYPOINT_MIN_WAIT + random VCC_WAYPOINT_RAND_WAIT);
                            };
                        };
                    };
                };
            } forEach allPlayers;
        };

        // Cleanup Logic
        { 
            private _u = _x;
            if ({_u distance _x < VCC_CLEANUP_DIST} count allPlayers == 0) then { deleteVehicle _u; };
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