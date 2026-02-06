// 1. THE KILL SWITCH & RESTART PROTECTION
VCC_TERMINATE_OLD_LOOP = true;
publicVariable "VCC_TERMINATE_OLD_LOOP";

if (time < 1) then { sleep 0.5; };

// 2. Load Config & Support
if (fileExists "VCC_config.sqf") then { call compile preprocessFileLineNumbers "VCC_config.sqf"; };
if (fileExists "VCC_Support.sqf") then { call compile preprocessFileLineNumbers "VCC_Support.sqf"; };
if (fileExists "VCC_miscFunctions.sqf") then { call compile preprocessFileLineNumbers "VCC_miscFunctions.sqf"; };

// 3. COMPILE FUNCTIONS 
if (fileExists "VCC_unifiedCombatSystem.sqf") then { call compile preprocessFileLineNumbers "VCC_unifiedCombatSystem.sqf"; };
if (fileExists "VCC_alife_routines.sqf") then { call compile preprocessFileLineNumbers "VCC_alife_routines.sqf"; };

if (isServer) then {
    // 4. DIAGNOSTICS
    diag_log "========================================";
    diag_log format ["VCC RESTART DIAG: Units [%1] | Groups [%2]", count allUnits, count allGroups];
    diag_log "========================================";

    // 5. INITIALIZE TRACKING & STASIS
    VCC_TrackedGroups = []; 
    
    {
        private _grp = _x;
        if (({isPlayer _x} count (units _grp)) == 0) then {
            VCC_TrackedGroups pushBackUnique _grp;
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

    // 6. THE EXECUTION GUARD
    if (isNil "VCC_SYSTEMS_RUNNING") then {
        VCC_SYSTEMS_RUNNING = true;
        
        if (fileExists "VCC_spawnArmy.sqf") then { [] execVM "VCC_spawnArmy.sqf"; };

        diag_log "VCC: Starting System Loops...";
        if (fileExists "VCC_unifiedCombatSystem.sqf") then { [] execVM "VCC_unifiedCombatSystem.sqf"; };
        if (fileExists "VCC_civilianSpawn.sqf") then { [] execVM "VCC_civilianSpawn.sqf"; };    
        if (fileExists "VCC_hideoutSystem.sqf") then { [] execVM "VCC_hideoutSystem.sqf"; };
        if (fileExists "VCC_alife_routines.sqf") then { [] execVM "VCC_alife_routines.sqf"; };
        if (fileExists "VCC_miscFunctions.sqf") then { [] execVM "VCC_miscFunctions.sqf"; };
        
        // --- FIXED QUOTE BELOW ---
        if (fileExists "VCC_StaticDefenses.sqf") then { [] execVM "VCC_StaticDefenses.sqf"; };
        
        [] spawn {
            sleep 20; 
            if (fileExists "VCC_missionGenerator.sqf") then { [] execVM "VCC_missionGenerator.sqf"; };
        };

        // Weather Loop
        [] spawn {
            while {true} do {
                if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {
                    VCC_SYSTEMS_RUNNING = nil;
                    diag_log "VCC: Weather Loop Terminated.";
                };
                300 setOvercast (random 1); 
                sleep (1800 + random 1800); 
            };
        };
    };
    
    VCC_TERMINATE_OLD_LOOP = false;
    publicVariable "VCC_TERMINATE_OLD_LOOP";
};

// 7. CLIENT SIDE
if (hasInterface) then {
    if (isNil "VCC_UI_RUNNING") then {
        VCC_UI_RUNNING = true;
        if (fileExists "VCC_squadDialogue.sqf") then { [] execVM "VCC_squadDialogue.sqf"; };
        if (fileExists "VCC_groupTracker.sqf") then { [] execVM "VCC_groupTracker.sqf"; };
    };
    [] spawn {
        waitUntil {time > 5};
        systemChat "VCC Framework: Systems Active. Army Spawning...";
    };
};