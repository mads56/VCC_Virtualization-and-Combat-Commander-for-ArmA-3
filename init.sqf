// 1. RESTART PROTECTION
VCC_TERMINATE_OLD_LOOP = true;
publicVariable "VCC_TERMINATE_OLD_LOOP";
sleep 1; 

if (isServer) then {
    {
        private _name = text _x;
        private _type = type _x;
        private _pos = locationPosition _x;
        private _mkrName = "";

        // Assign VCC types based on game's town size
        switch (_type) do {
            case "NameCityCapital": { _mkrName = format["town_big_%1", _name]; };
            case "NameCity":        { _mkrName = format["town_big_%1", _name]; };
            case "NameVillage":     { _mkrName = format["town_small_%1", _name]; };
        };

        if (_mkrName != "") then {
            private _m = createMarker [_mkrName, _pos];
            _m setMarkerType "Empty"; // Keep it invisible to players
            diag_log format ["VCC: Created town marker %1 at %2", _mkrName, _pos];
        };
    } forEach (nearestLocations [[worldSize/2, worldSize/2, 0], ["NameCityCapital", "NameCity", "NameVillage"], worldSize]);
};

// 2. GLOBAL CONFIG (Server Only)
if (isServer) then {
    missionNamespace setVariable ["GP_TotalPoints", 100, true];
    missionNamespace setVariable ["GP_Asset_Crate", "O_SupplyCrate_F", true];
    missionNamespace setVariable ["GP_Asset_Vehicle", "O_LSV_02_armed_F", true];
    missionNamespace setVariable ["GP_Asset_Infantry", "O_Soldier_F", true];
    missionNamespace setVariable ["GP_Asset_Parachute", "O_Parachute_02_F", true];
};

GP_CooldownActive = false;
GP_CooldownTime = 60;   

// 3. COMPILE FUNCTIONS (Defining the "Brain" without starting it)
// We "call compile" so the functions are available to be used immediately.
// 1. Compile all functions into memory first
if (fileExists "VCC_config.sqf") then { call compile preprocessFileLineNumbers "VCC_config.sqf"; };
if (fileExists "VCC_unifiedCombatSystem.sqf") then { call compile preprocessFileLineNumbers "VCC_unifiedCombatSystem.sqf"; };
if (fileExists "VCC_alife_routines.sqf") then { call compile preprocessFileLineNumbers "VCC_alife_routines.sqf"; };
if (fileExists "VCC_miscFunctions.sqf") then { call compile preprocessFileLineNumbers "VCC_miscFunctions.sqf"; };

// 2. WAIT for one frame to ensure the global variables are registered
uiSleep 0.1;

// 3. NOW start the spawning and the loops
if (fileExists "VCC_spawnArmy.sqf") then { [] execVM "VCC_spawnArmy.sqf"; };


if (isServer) then {
    // 4. INITIALIZE TRACKING & IMMEDIATE SHIELDING
    // We do this BEFORE starting any loops.
    VCC_TrackedGroups = []; 
    {
        private _grp = _x;
        if (({isPlayer _x} count (units _grp)) == 0) then {
            VCC_TrackedGroups pushBackUnique _grp;
            
            // Apply the Shield immediately to pre-placed editor units
            _grp setVariable ["VCC_isDismissed", true, true];
            _grp setVariable ["VCC_Order", "IDLE", true];

            {
                _x enableSimulationGlobal false;
                _x hideObjectGlobal true;
                _x disableAI "ALL";
                _x stop true;
            } forEach (units _grp);
            
            _grp setVariable ["VCC_LOD_State", "NONE", true];
            _grp setVariable ["VCC_IsCached", true, true];
        };
    } forEach allGroups;
    publicVariable "VCC_TrackedGroups";

    // 5. START SYSTEM LOOPS (The Execution Guard)
    if (isNil "VCC_SYSTEMS_RUNNING") then {
        VCC_SYSTEMS_RUNNING = true;
        
        // Start the background systems
        if (fileExists "VCC_civilianSpawn.sqf") then { [] execVM "VCC_civilianSpawn.sqf"; };    
        if (fileExists "VCC_hideoutSystem.sqf") then { [] execVM "VCC_hideoutSystem.sqf"; };

        // Start the Weather Loop
        [] spawn {
            while {true} do {
                if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {};
                300 setOvercast (random 1); 
                sleep (1800 + random 1800); 
            };
        };
    };
    
    VCC_TERMINATE_OLD_LOOP = false;
    publicVariable "VCC_TERMINATE_OLD_LOOP";
};

// 6. CLIENT SIDE SETUP
if (hasInterface) then {
    if (fileExists "VCC_squadDialogue.sqf") then { [] execVM "VCC_squadDialogue.sqf"; };
    if (fileExists "VCC_groupTracker.sqf") then { [] execVM "VCC_groupTracker.sqf"; };
    
    [] spawn {
        waitUntil {time > 5};
        systemChat "VCC Framework: Systems Active.";
    };
};