player addEventHandler ["Killed", { /* Optional: Penalty for squad death? */ }];

addMissionEventHandler ["EntityKilled", {
    params ["_unit", "_killer", "_instigator"];
    if (isNull _instigator) then {_instigator = _killer}; 

    // Only process if the person doing the killing is in the player's squad
    if (isPlayer (leader _instigator)) then {
        
        private _victimSide = side (group _unit);

        // 1. ENEMY INFANTRY (East OR Independent - adjusting for your targets)
        // If you want to get points for killing Indfor, add '|| _victimSide == independent'
        if (_victimSide == east) then {
            [1] remoteExec ["GP_fnc_updatePoints", 2];
        };
        
        // 2. ENEMY VEHICLES
        if (_unit isKindOf "AllVehicles" && !(unitIsUAV _unit) && _victimSide == east) then {
            [3] remoteExec ["GP_fnc_updatePoints", 2];
        };

        // 3. THE ACTUAL CIVILIAN CHECK
        // This ONLY triggers if the side is 'civilian'. Independent is now safe.
        if (_victimSide == civilian && isPlayer _instigator) then {
            [-25] remoteExec ["GP_fnc_updatePoints", 2];
            ["TaskFailed", ["", "WAR CRIME: Civilian Fatality"]] remoteExec ["BIS_fnc_showNotification", _instigator];
        };
    };
}];

player addEventHandler ["Killed", { /* Optional: Penalty for squad death? */ }];

// Add this to your mission's entity killed event handler (server-side preferred)
addMissionEventHandler ["EntityKilled", {
	params ["_unit", "_killer", "_instigator"];
	if (isNull _instigator) then {_instigator = _killer}; // Handle roadkill/explosives

	if (isPlayer (leader _instigator)) then {
		// 1. Enemy Infantry
		if (side _unit == east) then {[1] remoteExec ["GP_fnc_updatePoints", 2]};
		
		// 2. Enemy Vehicles
		if (_unit isKindOf "AllVehicles" && !(unitIsUAV _unit) && side _unit == east) then {
			[3] remoteExec ["GP_fnc_updatePoints", 2];
		};

		// 3. Civilians (The -25 Penalty)
		if (side _unit == civilian && isPlayer _instigator) then {
			[-25] remoteExec ["GP_fnc_updatePoints", 2];
			hintC "WAR CRIME COMMITTED: -25 Gear Points";
		};
	};
}];

// Function to apply the menu
fn_applyCSATMenu = {
    params ["_unit"];
    removeAllActions _unit;

    // Header / Status check
    _unit addAction [
        "<t color='#ff3b3b'>[CSAT COMMAND INTERFACE]</t>", 
        {
            private _gp = missionNamespace getVariable ["GP_TotalPoints", 0];
            private _status = if (GP_CooldownActive) then {"BUSY"} else {"READY"};
            hint parseText format ["<t size='1.2' color='#ff3b3b'>CSAT LOGISTICS</t><br/>Points: %1<br/>Comms: %2", _gp, _status];
        },
        nil, 0, false, false, "", "(_target == _this) && (leader group _target == _target)"
    ];

    // Request Qilin (Armed) - 50 GP
    _unit addAction [
        "  > Airdrop Qilin (Armed) [50 GP]", 
        {
            if (GP_CooldownActive) exitWith {hint "Comms busy. Wait for cooldown."};
            if ((missionNamespace getVariable "GP_TotalPoints") >= 50) then {
                [-50] remoteExec ["GP_fnc_updatePoints", 2];
                [_this select 1, "VEHICLE"] spawn fn_spawnCSATDrop;
            } else {hint "Insufficient GP!"};
        },
        nil, -1, false, false, "", "(_target == _this) && (leader group _target == _target)"
    ];

    _unit addAction [
    "  > Request Recon UAV (15 GP)", 
    {
        if (GP_CooldownActive) exitWith {hint "Comms busy."};
            if ((missionNamespace getVariable "GP_TotalPoints") >= 15) then {
                [-15] remoteExec ["GP_fnc_updatePoints", 2];
                [GP_CooldownTime] spawn GP_fnc_startCooldown;
                
                // Logic to reveal enemies in a 500m radius for 2 minutes
                [] spawn {
                    hint "UAV overhead. Linking data-feed...";
                    for "_i" from 1 to 12 do {
                        {
                            if (side _x == east) then { player reveal _x };
                        } forEach (player nearEntities ["Man", 500]);
                        sleep 10;
                    };
                    hint "UAV bingo fuel. Feed lost.";
                };
            } else {hint "Insufficient GP!"};
        },
        nil, -3, false, false, "", "(_target == _this) && (leader group _target == _target)"
    ];

    _unit addAction [
        "  > Deploy Tayran AR-2 Drone (25 GP)", 
        {
            if (GP_CooldownActive) exitWith {hint "Comms busy."};
            if ((missionNamespace getVariable "GP_TotalPoints") >= 25) then {
                [-25] remoteExec ["GP_fnc_updatePoints", 2];
                [GP_CooldownTime] spawn GP_fnc_startCooldown;
                
                private _pos = getPos player;
                private _uav = createVehicle ["O_UAV_01_F", [_pos select 0, _pos select 1, 10], [], 0, "FLY"];
                createVehicleCrew _uav;
                [_uav] joinSilent (group player);
                _uav flyInHeight 15;
                
                hint "Drone deployed. Set to autonomous tracking.";
            } else {hint "Insufficient GP!"};
        },
        nil, -4, false, false, "", "(_target == _this) && (leader group _target == _target)"
    ];

    _unit addAction [
        "  > Emergency Medical Pod (30 GP)", 
        {
            if (GP_CooldownActive) exitWith {hint "Comms busy."};
            if ((missionNamespace getVariable "GP_TotalPoints") >= 30) then {
                [-30] remoteExec ["GP_fnc_updatePoints", 2];
                [GP_CooldownTime] spawn GP_fnc_startCooldown;
                
                private _pod = createVehicle ["Land_Pod_Heli_Transport_04_medevac_F", (player getPos [15, getDir player]), [], 0, "NONE"];
                hint "Medical Pod deployed. Stand near for triage.";
                
                [_pod] spawn {
                    params ["_pod"];
                    for "_i" from 1 to 60 do { // Lives for 60 seconds
                        {
                            _x setDamage 0;
                        } forEach (nearestObjects [_pod, ["Man"], 10]);
                        sleep 2;
                    };
                    deleteVehicle _pod;
                    hint "Medical Pod depleted.";
                };
            } else {hint "Insufficient GP!"};
        },
        nil, -6, false, false, "", "(_target == _this) && (leader group _target == _target)"
    ];

    _unit addAction [
        "  > Airdrop MSE-3 Marid APC (80 GP)", 
        {
            if (GP_CooldownActive) exitWith {hint "Comms busy."};
            if ((missionNamespace getVariable "GP_TotalPoints") >= 80) then {
                [-80] remoteExec ["GP_fnc_updatePoints", 2];
                [player, "O_APC_Wheeled_02_rcws_v2_F"] spawn fn_spawnCSATDrop; // Uses your drop logic
                hint "Heavy Armor inbound. Clear the LZ!";
            } else {hint "Insufficient GP!"};
        },
        nil, -5, false, false, "", "(_target == _this) && (leader group _target == _target)"
    ];

    // Request Infantry Reinforcements - 40 GP
    _unit addAction [
        "  > Paratrooper Squad [40 GP]", 
        {
            if (GP_CooldownActive) exitWith {hint "Comms busy. Wait for cooldown."};
            if ((missionNamespace getVariable "GP_TotalPoints") >= 40) then {
                [-40] remoteExec ["GP_fnc_updatePoints", 2];
                [_this select 1] spawn {
                    params ["_leader"];
                    [GP_CooldownTime] spawn GP_fnc_startCooldown;
                    private _group = createGroup [east, true];
                    for "_i" from 1 to 4 do {
                        private _u = _group createUnit [missionNamespace getVariable "GP_Asset_Infantry", [getPos _leader select 0, getPos _leader select 1, 100], [], 0, "NONE"];
                        private _p = createVehicle [missionNamespace getVariable "GP_Asset_Parachute", getPos _u, [], 0, "CAN_COLLIDE"];
                        _u moveInDriver _p;
                        [_u] joinSilent (group _leader);
                        sleep 0.5;
                    };
                };
            } else {hint "Insufficient GP!"};
        },
        nil, -2, false, false, "", "(_target == _this) && (leader group _target == _target)"
    ];
};



// Initial and Respawn application
[player] call fn_applyCSATMenu;
player addEventHandler ["Respawn", { params ["_unit"]; [_unit] call fn_applyCSATMenu; }];


// Re-apply every time they respawn
player addEventHandler ["Respawn", {
    params ["_unit", "_corpse"];
    [_unit] call fn_applyLogisticsMenu;
}];