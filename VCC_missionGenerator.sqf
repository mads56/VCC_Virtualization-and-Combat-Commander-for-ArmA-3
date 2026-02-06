/*
    VCC Mission Generator - Global Scope Edition
    File: VCC_missionGenerator.sqf
    
    FEATURE LIST:
    - Highly Customizable via Section 1.
    - Persistence via missionNamespace.
    - Fixes "Generic Error" in distance checks.
    - Fixes "Missing )" error caused by Object-to-String conversion.
*/

if (!isServer) exitWith {};

diag_log "VCC DEBUG: Mission Generator Initializing...";

// --- 1. CONFIGURATION (CUSTOMIZE HERE) ---
VCC_MISSION_INTERVAL    = [400, 600, 900]; // [Min, Mid, Max] seconds between missions
VCC_MISSION_TARGET_OBJ  = "Box_FIA_Ammo_F"; // The object used for "Cache" missions
VCC_MISSION_START_DELAY = 10;              // Seconds to wait after mission start before first roll

// Mission Specific Tunables
VCC_CFG_SEARCH_TIME     = 120; // Seconds to search a city
VCC_CFG_RIOT_TIME       = 60;  // Seconds to disperse a crowd
VCC_CFG_MED_TIME        = 180; // Seconds to hold for Medical Aid
VCC_CFG_DEFEND_TIME     = 300; // Seconds to defend a cache
VCC_CFG_PATROL_DIST     = 30;  // Distance required to "hit" a checkpoint
VCC_CFG_PRESENCE_DIST   = 40;  // How close players must be to progress timers

// Rewards (Political Heat Change)
VCC_REW_CACHE   = -0.10;
VCC_REW_SEARCH  = -0.05;
VCC_REW_RIOT    = -0.10;
VCC_REW_MEDICAL = -0.15;
VCC_REW_PATROL  = -0.10;
VCC_REW_IED     = 0.10;
VCC_REW_DEFEND  = 0.10;

// --- 2. CORE UTILITIES ---

VCC_fnc_rewardMission = {
    params ["_heatChange", ["_msg", "The local political landscape has shifted."]];
    private _current = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", 0.5];
    missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", ((_current + _heatChange) max 0) min 1, true];
    ["VCC_TaskSuccess", ["Mission Accomplished", _msg]] remoteExec ["BIS_fnc_showNotification", 0];
};

VCC_fnc_getNearbyCities = {
    params [["_pos", [0,0,0], [[]]], ["_rad", worldSize, [0]]];
    if (count _pos < 3) then { _pos pushBack 0 }; 
    nearestLocations [_pos, ["NameCity", "NameVillage", "NameCityCapital"], _rad]
};

VCC_fnc_createTaskLifecycle = {
    params ["_side", "_idPrefix", "_content", "_pos", "_type", "_reward", "_rewardMsg", "_condition", ["_args", []], ["_cleanup", {}]];
    
    private _taskID = format["vcc_%1_%2", _idPrefix, round(time)];
    private _taskArgsVar = format["%1_args", _taskID];
    
    missionNamespace setVariable [_taskArgsVar, _args];

    [_side, [_taskID], _content, _pos, "CREATED", 5, true, _type] call BIS_fnc_taskCreate;

    [_taskID, _reward, _rewardMsg, _condition, _cleanup, _taskArgsVar] spawn {
        params ["_id", "_rew", "_msg", "_cond", "_cln", "_argsVar"];
        
        waitUntil { 
            sleep 2; 
            private _currentArgs = missionNamespace getVariable [_argsVar, []];
            // Passing args as a wrapped array ensures 'params' in conditions always works
            private _result = [_currentArgs] call _cond;
            if (isNil "_result") then { _result = false };
            (_result isEqualTo true) 
        };

        [_id, "SUCCEEDED"] call BIS_fnc_taskSetState;
        [_rew, _msg] call VCC_fnc_rewardMission;
        call _cln;
        
        sleep 30; 
        [_id] call BIS_fnc_deleteTask;
        missionNamespace setVariable [_argsVar, nil];
    };
    true
};

VCC_fnc_checkPresenceTimer = {
    params [["_pos", [], [[]]], ["_targetTime", 60, [0]], ["_dist", 50, [0]], ["_enemyDist", 0, [0]]];
    
    if (_pos isEqualTo [] || {count _pos < 2}) exitWith { false };

    private _posID = format ["%1_%2", round(_pos select 0), round(_pos select 1)];
    private _varName = format ["VCC_Timer_%1", _posID];
    
    private _playersNear = false;
    { if (alive _x && {(_x distance _pos) < _dist}) exitWith { _playersNear = true }; } forEach allPlayers;

    private _enemiesClear = true;
    if (_enemyDist > 0) then {
        { if (side _x == resistance && {alive _x} && {(_x distance _pos) < _enemyDist}) exitWith { _enemiesClear = false }; } forEach allUnits;
    };

    if (_playersNear && _enemiesClear) then {
        private _currentProgress = missionNamespace getVariable [_varName, 0];
        _currentProgress = _currentProgress + 2; 
        missionNamespace setVariable [_varName, _currentProgress];
        (_currentProgress >= _targetTime)
    } else {
        false
    };
};

// --- 3. MISSION FUNCTIONS ---

VCC_fnc_mission_clearHideout = {
    params ["_side"];
    private _hideouts = allMissionObjects VCC_MISSION_TARGET_OBJ select {alive _x};
    if (_hideouts isEqualTo []) exitWith { false };
    private _target = selectRandom _hideouts;

    [_side, "cache", 
        ["Intelligence suggests a weapon cache is located here. Destroy it.", "Destroy Cache", ""], 
        getPosATL _target, "destroy", VCC_REW_CACHE, "Supply lines disrupted.", 
        { params ["_t"]; (isNull _t || {!alive _t}) }, 
        _target 
    ] call VCC_fnc_createTaskLifecycle;
};

VCC_fnc_mission_searchSeizure = {
    params ["_side"];
    private _cities = [[worldSize/2, worldSize/2, 0], worldSize] call VCC_fnc_getNearbyCities;
    if (_cities isEqualTo []) exitWith { false };
    private _pos = locationPosition (selectRandom _cities);

    [_side, "search", ["Search buildings and seize assets.", "Search and Seizure", ""], _pos, "search", VCC_REW_SEARCH, "Contraband seized.", 
        { params ["_p"]; [_p, VCC_CFG_SEARCH_TIME, VCC_CFG_PRESENCE_DIST] call VCC_fnc_checkPresenceTimer }, _pos
    ] call VCC_fnc_createTaskLifecycle;
};

VCC_fnc_mission_civilUnrest = {
    params ["_side"];
    private _cities = [[worldSize/2, worldSize/2, 0], worldSize] call VCC_fnc_getNearbyCities;
    if (_cities isEqualTo []) exitWith { false };
    private _pos = locationPosition (selectRandom _cities);
    private _isWest = (_side == west);

    // --- NEW: Spawn Rioters ---
    private _grp = createGroup [civilian, true];
    private _count = [3, 6] call BIS_fnc_randomInt;

    for "_i" from 1 to _count do {
        // Find a random position within 20m of the mission center
        private _spawnPos = [_pos, 0, 20, 2, 0, 20, 0] call BIS_fnc_findSafePos;
        private _civClass = selectRandom ["C_man_1", "C_man_polo_1_F", "C_man_shorts_1_F", "C_man_w_worker_F"]; 
        private _unit = _grp createUnit [_civClass, _spawnPos, [], 0, "NONE"];

        // VACCINATION: Prevent this unit from ever being registered as a sleeper
        _unit setVariable ["VCC_isSleeper", false, true];
        
        // Optional: Make them look like rioters (animations or gear)
        _unit setVariable ["VCC_Ignore", true, true]; // Keep commander from messing with them
    };

    // Add a simple wander behavior so they don't just stand in a perfect circle
    [_grp, _pos, 30] call bis_fnc_taskPatrol;
    // --------------------------

    private _cond = if (_isWest) then {
        { params ["_p"]; [_p, VCC_CFG_RIOT_TIME, VCC_CFG_PRESENCE_DIST, 40] call VCC_fnc_checkPresenceTimer }
    } else {
        {
            params ["_p"];
            private _uCount = {side _x == east && _x distance _p < 100} count allUnits;
            private _armorNear = { _x distance _p < 100 && (_x isKindOf 'Tank' || _x isKindOf 'Wheeled_APC_F') } count vehicles > 0;
            (_uCount > 8 || _armorNear)
        }
    };

    [_side, "riot", ["Disperse the crowd.", "Civil Unrest", ""], _pos, "group", VCC_REW_RIOT, "Order restored.", _cond, _pos] call VCC_fnc_createTaskLifecycle;
};

VCC_fnc_mission_medicalAid = {
    params ["_side"];
    private _cities = [[worldSize/2, worldSize/2, 0], worldSize] call VCC_fnc_getNearbyCities;
    if (_cities isEqualTo []) exitWith { false };
    private _pos = locationPosition (selectRandom _cities);

    [_side, "med", ["Secure area for 3 mins for medical distribution.", "Medical Aid", ""], _pos, "help", VCC_REW_MEDICAL, "Population grateful.", 
        { params ["_p"]; [_p, VCC_CFG_MED_TIME, VCC_CFG_PRESENCE_DIST, 150] call VCC_fnc_checkPresenceTimer }, _pos
    ] call VCC_fnc_createTaskLifecycle;
};

VCC_fnc_mission_coinPatrol = {
    params ["_side"];
    private _cities = [[worldSize/2, worldSize/2, 0], worldSize] call VCC_fnc_getNearbyCities;
    if (_cities isEqualTo []) exitWith { false };
    private _center = locationPosition (selectRandom _cities);

    private _p1 = [_center, 50, 200, 3] call BIS_fnc_findSafePos;
    private _p2 = [_center, 200, 400, 3] call BIS_fnc_findSafePos;
    if (count _p1 < 2) then { _p1 = _center };
    if (count _p2 < 2) then { _p2 = _center };

    private _m = createMarker [format["vcc_p_%1", round(time)], _p1];
    _m setMarkerType "hd_dot"; _m setMarkerText "Checkpoint Alpha";

    [_side, "patrol", ["Patrol the designated points.", "COIN Patrol", ""], _center, "walk", VCC_REW_PATROL, "Area security improved.", 
        { 
            params ["_pts"];
            private _v1 = { alive _x && _x distance (_pts select 0) < VCC_CFG_PATROL_DIST } count allPlayers > 0;
            private _v2 = { alive _x && _x distance (_pts select 1) < VCC_CFG_PATROL_DIST } count allPlayers > 0;
            (_v1 && _v2)
        }, 
        [_p1, _p2],
        { deleteMarker _m; }
    ] call VCC_fnc_createTaskLifecycle;
};

// --- 4. INSURGENT MISSIONS ---

VCC_fnc_mission_plantIED = {
    params ["_side"];
    private _road = [[worldSize/2, worldSize/2, 0], 2000] call BIS_fnc_nearestRoad;
    if (isNull _road) exitWith { false };
    private _pos = getPosATL _road;

    [_side, "ied", ["Plant an explosive.", "Plant IED", ""], _pos, "mine", VCC_REW_IED, "MSR disrupted.", 
        {
            params ["_targetPos"];
            private _isNear = { alive _x && _x distance _targetPos < 10 } count allPlayers > 0;
            if (_isNear) then {
                private _ied = createMine ['IEDLandBig_Remote_Ammo', _targetPos, [], 0];
                resistance revealMine _ied;
                true
            } else { false };
        }, _pos
    ] call VCC_fnc_createTaskLifecycle;
};

VCC_fnc_mission_defendCache = {
    params ["_side"];
    private _caches = allMissionObjects VCC_MISSION_TARGET_OBJ select {alive _x};
    if (_caches isEqualTo []) exitWith { false };
    private _target = selectRandom _caches;

    [_side, "defend", ["Hold the cache for 5 minutes.", "Defend Cache", ""], getPosATL _target, "defend", VCC_REW_DEFEND, "Cache secured.", 
        {
            params ["_target"];
            if (isNull _target || {!alive _target}) exitWith { true }; 
            
            private _netID = _target call BIS_fnc_netId;
            private _varName = format ["VCC_DEF_T_%1", _netID];
            private _endTime = missionNamespace getVariable [_varName, -1];
            
            if (_endTime == -1) then { 
                _endTime = time + VCC_CFG_DEFEND_TIME; 
                missionNamespace setVariable [_varName, _endTime];
            };
            
            (time > _endTime)
        }, 
        _target 
    ] call VCC_fnc_createTaskLifecycle;
};

// --- 5. TRIGGER & LOOP ---
VCC_fnc_triggerRandomMission = {
    params ["_side"];
    private _coinMissions = [VCC_fnc_mission_clearHideout, VCC_fnc_mission_searchSeizure, VCC_fnc_mission_civilUnrest, VCC_fnc_mission_medicalAid, VCC_fnc_mission_coinPatrol];
    private _insMissions  = [VCC_fnc_mission_plantIED, VCC_fnc_mission_defendCache];
    if (_side in [west, east]) then { [_side] call (selectRandom _coinMissions); };
    if (_side == resistance) then { [_side] call (selectRandom _insMissions); };
};

[] spawn {
    waitUntil {
        (time > VCC_MISSION_START_DELAY) || 
        (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP})
    };
    if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {};
    
    while {true} do {
        if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {};
        sleep (random VCC_MISSION_INTERVAL);
        { if (_x countSide allPlayers > 0) then { [_x] call VCC_fnc_triggerRandomMission; }; } forEach [west, east, resistance];
    };
};