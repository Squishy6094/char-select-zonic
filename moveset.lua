gZonicStates = {}
for i = 0, MAX_PLAYERS - 1 do
    gZonicStates[i] = {
        faceAngleAnim = 0,
        tiltAngleAnim = 0,
        wasUnderwater = false,
        lastFVel = 0,
        prevYVel = 0,
    }
end

local ACT_ZONIC_WALKING = allocate_mario_action(ACT_GROUP_MOVING)
local ACT_ZONIC_ROLL = allocate_mario_action(ACT_GROUP_MOVING | ACT_FLAG_SHORT_HITBOX)
local ACT_ZONIC_JUMP = allocate_mario_action(ACT_GROUP_AIRBORNE | ACT_FLAG_AIR | ACT_FLAG_CONTROL_JUMP_HEIGHT)
local ACT_ZONIC_SLAM = allocate_mario_action(ACT_GROUP_AIRBORNE | ACT_FLAG_AIR)
local ACT_ZONIC_SLAM_LAND = allocate_mario_action(ACT_GROUP_STATIONARY)
local ACT_ZONIC_WALL_CLING = allocate_mario_action(ACT_GROUP_AIRBORNE | ACT_FLAG_AIR)
local ACT_ZONIC_WALL_KICK = allocate_mario_action(ACT_GROUP_AIRBORNE | ACT_FLAG_AIR)
local ACT_ZONIC_KICK = allocate_mario_action(ACT_GROUP_AIRBORNE | ACT_FLAG_AIR)

local function is_underwater(m)
    return m.pos.y + 140 < m.waterLevel
end

local function apply_zonic_slope_accel(m)
    if not m then return end
    local slopeAccel;

    local floor = m.floor;
    if not floor then return end
    --[[
    local steepness = math.sqrt(floor.normal.x * floor.normal.x + floor.normal.z * floor.normal.z);

    local normalY = floor.normal.y;
    local floorDYaw = m.floorAngle - m.faceAngle.y;

    if (mario_floor_is_slope(m) ~= 0) then
        local slopeClass = 0;

        if (m.action ~= ACT_SOFT_BACKWARD_GROUND_KB and m.action ~= ACT_SOFT_FORWARD_GROUND_KB) then
            slopeClass = mario_get_floor_class(m);
        end

        
        if slopeClass == SURFACE_CLASS_VERY_SLIPPERY then
            slopeAccel = 5.3;
        elseif slopeClass == SURFACE_CLASS_SLIPPERY then
            slopeAccel = 2.7;
        elseif slopeClass == SURFACE_CLASS_NOT_SLIPPERY then
            slopeAccel = 0.0;
        else
            slopeAccel = 1.7;
        end

        if (floorDYaw > -0x4000 and floorDYaw < 0x4000) then
            m.forwardVel = m.forwardVel + slopeAccel * steepness;
        else
            m.forwardVel = m.forwardVel - slopeAccel * steepness;
        end
    end
    ]]

    m.slideYaw = m.faceAngle.y;

    m.slideVelX = m.forwardVel * sins(m.faceAngle.y);
    m.slideVelZ = m.forwardVel * coss(m.faceAngle.y);

    m.vel.x = m.slideVelX;
    m.vel.y = 0.0;
    m.vel.z = m.slideVelZ;

    mario_update_moving_sand(m);
    mario_update_windy_ground(m);
end

local hardCap = 130
---@param m MarioState
local function update_zonic_walking_speed(m)
    if not m then return end
    local targetSpeed;

    local maxTargetSpeed = 50;
    if (m.floor and m.floor.type == SURFACE_SLOW) then
        maxTargetSpeed = 40.0;
    end

    targetSpeed = m.intendedMag/32*maxTargetSpeed;

    if (m.quicksandDepth > 10.0) then
        targetSpeed = targetSpeed * 6.25 / m.quicksandDepth;
    end

    if is_underwater(m) then
        targetSpeed = targetSpeed * 0.5;
    end

    local accelAngle = (0x4000 - math.abs(math.s16(m.floorAngle - m.faceAngle.y)))/0x4000/m.floor.normal.y
    local uphillSlippery = mario_floor_is_slippery(m) ~= 0 and accelAngle < 0
    if m.floor.normal.y < 0.99 then
        if uphillSlippery then
            targetSpeed = math.abs(targetSpeed + 5)*(accelAngle*2)
        else
            targetSpeed = targetSpeed*(1+accelAngle*0.5)
        end
    end

    if m.forwardVel < 25 and not uphillSlippery then -- Push Accel
        m.forwardVel = m.forwardVel + 1
        set_mario_particle_flags(m, PARTICLE_DUST, 0);
    else
        if m.forwardVel < targetSpeed then  -- Build Accel
            m.forwardVel = m.forwardVel*1.02
        else
            if accelAngle < 0.1 then -- Kill speed if over top uphill
                m.forwardVel = math.lerp(m.forwardVel, targetSpeed, 0.01)
            end
        end
        if m.forwardVel > targetSpeed + 10 then
            set_mario_particle_flags(m, PARTICLE_DUST, 0);
        end
    end

    local turnRadius = 0x500*math.clamp(targetSpeed/m.forwardVel, 1, 2)
    m.faceAngle.y = m.intendedYaw - approach_s32(math.s16(m.intendedYaw - m.faceAngle.y), 0, turnRadius, turnRadius);

    apply_zonic_slope_accel(m);
end

---@param m MarioState
local function act_zonic_walking(m)
    if not m then return 0 end
    local startYaw = m.faceAngle.y;

    mario_drop_held_object(m);

    --[[
    if (should_begin_sliding(m) ~= 0) then
        return set_mario_action(m, ACT_BEGIN_SLIDING, 0);
    end
    ]]

    if (m.input & INPUT_FIRST_PERSON ~= 0) then
        return begin_braking_action(m);
    end

    if (m.input & INPUT_A_PRESSED ~= 0) then
        return set_jump_from_landing(m);
    end

    if (check_ground_dive_or_punch(m) ~= 0) then
        return 1;
    end

    if (m.input & INPUT_ZERO_MOVEMENT ~= 0) then
        if m.forwardVel > 15 then
            m.forwardVel = m.forwardVel - 2
        else
            return begin_braking_action(m);
        end
    end

    if (analog_stick_held_back(m) ~= 0 and m.forwardVel >= 16.0) then
        return set_mario_action(m, ACT_TURNING_AROUND, 0);
    end

    if (m.input & INPUT_Z_DOWN ~= 0) then
        return set_mario_action(m, ACT_CROUCH_SLIDE, 0);
    end

    m.actionState = 0;

    local startPos = {x = 0, y = 0, z = 0}
    vec3f_copy(startPos, m.pos);
    update_zonic_walking_speed(m);

    local step = perform_ground_step(m)
    if step == GROUND_STEP_LEFT_GROUND then
        set_mario_action(m, ACT_FREEFALL, 0);
        set_character_animation(m, CHAR_ANIM_GENERAL_FALL);
    elseif step == GROUND_STEP_NONE then
        anim_and_audio_for_walk(m)
    elseif step == GROUND_STEP_HIT_WALL then
        push_or_sidle_wall(m, startPos)
        m.actionTimer = 0;
    end

    check_ledge_climb_down(m);
    tilt_body_walking(m, startYaw);
    return 0;
end

---@param m MarioState
local function update_zonic_rolling_speed(m)
    local accelAngle = (1 - m.floor.normal.y)
    local fVel = math.max(m.forwardVel, math.sqrt(m.vel.x^2 + m.vel.z^2)) - 0.1
    local slippery = mario_floor_is_slippery(m) ~= 0
    m.vel.x = sins(m.faceAngle.y)*fVel
    m.vel.z = coss(m.faceAngle.y)*fVel

    m.vel.x = m.vel.x + sins(m.floorAngle)*accelAngle*(slippery and 15 or 10)
    m.vel.z = m.vel.z + coss(m.floorAngle)*accelAngle*(slippery and 15 or 10)

    m.faceAngle.y = atan2s(m.vel.z, m.vel.x)
    m.faceAngle.y = m.intendedYaw - approach_s32(math.s16(m.intendedYaw - m.faceAngle.y), 0, 0x100, 0x100);
    m.forwardVel = math.clamp(math.sqrt(m.vel.x^2 + m.vel.z^2), -hardCap, hardCap)
    m.vel.y = m.forwardVel*-accelAngle
end

---@param m MarioState
local function act_zonic_roll(m)
    if not m then return 0 end
    local isSpindash = m.actionArg == 1
    if not isSpindash then
        if m.actionTimer > 20 then
            if (m.input & INPUT_Z_DOWN == 0) then
                return set_mario_action(m, ACT_WALKING, 0);
            end
        else
            m.actionTimer = m.actionTimer + 1
        end

        if m.controller.buttonDown & B_BUTTON ~= 0 then
            play_character_sound(m, CHAR_SOUND_YAHOO)
            return set_mario_action(m, ACT_ZONIC_ROLL, 1)
        end
    else
        if m.actionTimer < 30 then
            m.actionTimer = m.actionTimer + 1
        else
            set_mario_particle_flags(m, PARTICLE_DUST, 0);
        end

        set_mario_xy_from_f_vel(m, math.lerp(m.forwardVel, 0, 0.2))
        if m.controller.buttonDown & B_BUTTON == 0 then
            m.faceAngle.y = m.intendedYaw
            m.forwardVel = m.actionTimer*3
            update_zonic_rolling_speed(m);
            return set_mario_action(m, ACT_ZONIC_ROLL, 0)
        end
    end

    if (m.input & INPUT_A_PRESSED ~= 0) then
        return set_mario_action(m, ACT_JUMP, 0)
    end

    if (m.forwardVel < 10) and  m.floor.normal.y >= 0.95 and not isSpindash then
        return set_mario_action(m, ACT_CROUCHING, 0)
    end

    local step = perform_ground_step(m)
    if step == GROUND_STEP_LEFT_GROUND then
        set_mario_action(m, ACT_FREEFALL, 0)
    elseif step == GROUND_STEP_HIT_WALL then
        mario_bonk_reflection(m, 0)
    end

    update_zonic_rolling_speed(m);
    set_character_animation(m, CHAR_ANIM_SINGLE_JUMP);
    if not isSpindash then
        m.marioObj.header.gfx.animInfo.animAccel = 0x10000 * math.clamp(m.forwardVel/50, 0.2, 2)
        m.faceAngle.y = m.intendedYaw - approach_s32(math.s16(m.intendedYaw - m.faceAngle.y), 0, 0x100, 0x100);
    else
        m.marioObj.header.gfx.animInfo.animAccel = 0x10000 * m.actionTimer*0.1
        m.marioObj.header.gfx.angle.y = m.intendedYaw
    end
end

---@param m MarioState
local function act_zonic_jump(m)
    if not m then return 0 end
    if (check_kick_or_dive_in_air(m) ~= 0) then
        return 1;
    end

    if m.actionState == 0 then
        local targetVel = is_underwater(m) and 120 or 60
        m.vel.y = targetVel
        --[[
        local rotIntensity = 0x8000
        local normal = {
            x = m.floor.normal.x*rotIntensity,
            y = m.floor.normal.y*rotIntensity,
            z = m.floor.normal.z*rotIntensity,
        }
        vec3f_rotate_zxy(m.vel, normal)

        if math.abs(math.s16(m.floorAngle - m.faceAngle.y)) > 0x4000 then
            -- Flip Y Change
            m.vel.y = targetVel + math.abs(m.vel.y - targetVel)
        end
        ]]
        m.actionState = m.actionState + 1
    end

    play_mario_sound(m, SOUND_ACTION_TERRAIN_JUMP, 0);
    common_air_action_step(m, ACT_WALKING, CHAR_ANIM_SINGLE_JUMP,
                           AIR_STEP_CHECK_LEDGE_GRAB | AIR_STEP_CHECK_HANG);
    return 0;
end

---@param m MarioState
local function act_zonic_slam(m)
    if not m then return 0 end
    local e = gZonicStates[m.playerIndex]

    if m.actionState == 0 then
        e.lastFVel = m.forwardVel
        m.actionState = m.actionState + 1
    end

    play_sound_if_no_flag(m, SOUND_ACTION_THROW, MARIO_ACTION_SOUND_PLAYED);
    set_character_animation(m, CHAR_ANIM_GROUND_POUND);

    local stepResult = perform_air_step(m, 0);
    m.forwardVel = 0
    m.vel.x = 0
    m.vel.z = 0
    m.vel.y = math.min(-e.lastFVel*1.5, -75)
    if (stepResult == AIR_STEP_LANDED) then
        if (should_get_stuck_in_ground(m) ~= 0) then
            queue_rumble_data_mario(m, 5, 80);
            play_character_sound(m, CHAR_SOUND_OOOF);
            set_mario_particle_flags(m, PARTICLE_MIST_CIRCLE, 0);
            set_mario_action(m, ACT_BUTT_STUCK_IN_GROUND, 0);
        else
            play_mario_heavy_landing_sound(m, SOUND_ACTION_TERRAIN_HEAVY_LANDING);
            if (check_fall_damage(m, ACT_HARD_BACKWARD_GROUND_KB) == 0) then
                set_mario_particle_flags(m, (PARTICLE_MIST_CIRCLE | PARTICLE_HORIZONTAL_STAR), 0);
                set_mario_action(m, ACT_GROUND_POUND_LAND, 0);
            end
        end
        if (m.playerIndex == 0) then set_camera_shake_from_hit(SHAKE_GROUND_POUND); end
    end
end

---@param m MarioState
local function act_zonic_slam_land(m)
    if not m then return 0 end
    local e = gZonicStates[m.playerIndex]
    m.actionState = 1;
    if (m.input & INPUT_UNKNOWN_10 ~= 0) then
        return drop_and_set_mario_action(m, ACT_SHOCKWAVE_BOUNCE, 0);
    end

    if (m.input & INPUT_OFF_FLOOR ~= 0) then
        return set_mario_action(m, ACT_FREEFALL, 0);
    end

    if (m.input & INPUT_ABOVE_SLIDE ~= 0) then
        m.forwardVel = e.lastFVel
        return set_mario_action(m, ACT_ZONIC_ROLL, 0);
    end

    if m.input & INPUT_A_PRESSED ~= 0 then
        m.forwardVel = e.lastFVel*0.95
        m.faceAngle.y = m.intendedYaw
        return set_mario_action(m, ACT_JUMP, 0);
    end

    if m.input & INPUT_B_PRESSED ~= 0 then
        return set_mario_action(m, ACT_ZONIC_ROLL, 1);
    end

    landing_step(m, CHAR_ANIM_GROUND_POUND_LANDING, ACT_BUTT_SLIDE_STOP);
    return 0;
end

---@param m MarioState
local function act_zonic_wall_cling(m)
    if not m then return 0 end
    local e = gZonicStates[m.playerIndex]

    if m.actionState == 0 then
        e.lastFVel = m.forwardVel
        m.actionState = m.actionState + 1
    end

    m.forwardVel = 0
    m.actionTimer = m.actionTimer + 1

    if m.actionTimer > 30 then
        m.vel.y = math.clamp(m.vel.y - 1, -40, 0)
        m.pos.y = math.max(m.pos.y + m.vel.y, m.floorHeight)
        m.marioObj.header.gfx.pos.y = m.pos.y
        if m.actionTimer > 60 then
            return set_mario_action(m, ACT_FREEFALL, 0)
        end
    else
        m.vel.y = 0
    end

    if not m.wall then
        return set_mario_action(m, ACT_FREEFALL, 0)
    end
    
    m.marioObj.header.gfx.angle.y = atan2s(m.wallNormal.z, m.wallNormal.x)
    m.marioObj.header.gfx.angle.x = 0
    if m.input & INPUT_A_PRESSED ~= 0 then
        m.faceAngle.y = atan2s(m.wallNormal.z, m.wallNormal.x)
        return set_mario_action(m, ACT_WALL_KICK_AIR, 0);
    end
end

---@param m MarioState
local function act_zonic_wall_kick(m)
    if not m then return 0 end
    local e = gZonicStates[m.playerIndex]

    if m.actionState == 0 then
        m.forwardVel = math.max(e.lastFVel, 30) * (1 - math.clamp(m.actionTimer - 10, 0, 20)/20*0.25)
        m.vel.y = math.max(m.forwardVel*0.5, 30)
        e.lastFVel = 0
        m.actionState = m.actionState + 1
    end

    m.actionTimer = m.actionTimer + 1

    if (check_kick_or_dive_in_air(m) ~= 0) then
        return 1;
    end

    play_mario_jump_sound(m);
    common_air_action_step(m, ACT_ZONIC_ROLL, CHAR_ANIM_DOUBLE_JUMP_RISE, AIR_STEP_NONE);
    m.marioObj.header.gfx.angle.x = 0x4000 - 0x4000*coss(atan2s(m.vel.y, m.forwardVel))

    return 0;
end

---@param m MarioState
local function act_zonic_wall_kick_gravity(m)
    if not m then return 0 end
    if m.actionTimer < 10 and m.vel.y > 0 then
        m.vel.y = m.vel.y - 1
    else
        m.vel.y = m.vel.y - 4
    end
    m.vel.y = math.max(m.vel.y, -75)
end


local function act_zonic_kick(m)
    if not m then return 0 end
    local e = gZonicStates[m.playerIndex]
    local animFrame;

    if (m.actionState == 0) then
        if (m.input & INPUT_Z_DOWN ~= 0) then
            return set_mario_action(m, ACT_GROUND_POUND, 0);
        end

        play_character_sound_if_no_flag(m, CHAR_SOUND_PUNCH_HOO, MARIO_ACTION_SOUND_PLAYED);
        m.marioObj.header.gfx.animInfo.animID = -1;
        set_character_animation(m, CHAR_ANIM_AIR_KICK);
        m.actionState = 1;

        m.vel.y = math.max(m.forwardVel*0.5, 10)
    end
    if m.vel.y > 0 then
        m.forwardVel = m.forwardVel*0.975
    end

    animFrame = m.marioObj.header.gfx.animInfo.animFrame;
    if (animFrame == 0) then
        m.marioBodyState.punchState = (2 << 6) | 6;
    end
    if (animFrame >= 0 and animFrame < 8) then
        m.flags = m.flags | MARIO_KICKING;
    end

    update_air_without_turn(m);

    local step = perform_air_step(m, 0)
    if step == AIR_STEP_LANDED then
        if (check_fall_damage_or_get_stuck(m, ACT_HARD_BACKWARD_GROUND_KB) == 0) then
            set_mario_action(m, ACT_JUMP_LAND, 0);
        end
    elseif step == AIR_STEP_HIT_WALL then
        if (m.wall == nil and gServerSettings.bouncyLevelBounds ~= BOUNCY_LEVEL_BOUNDS_OFF) then return 0 end
        mario_set_forward_vel(m, 0.0);
    end

    return 0;
end

hook_mario_action(ACT_ZONIC_WALKING, act_zonic_walking)
hook_mario_action(ACT_ZONIC_ROLL, act_zonic_roll, INT_SLIDE_KICK)
hook_mario_action(ACT_ZONIC_JUMP, act_zonic_jump, INT_TRIP)
hook_mario_action(ACT_ZONIC_SLAM, act_zonic_slam, INT_GROUND_POUND)
hook_mario_action(ACT_ZONIC_SLAM_LAND, act_zonic_slam_land, INT_GROUND_POUND)
hook_mario_action(ACT_ZONIC_WALL_CLING, act_zonic_wall_cling)
hook_mario_action(ACT_ZONIC_WALL_KICK, {every_frame = act_zonic_wall_kick, gravity = act_zonic_wall_kick_gravity})
hook_mario_action(ACT_ZONIC_KICK, act_zonic_kick, INT_GROUND_POUND)

local function before_action(m, nextAct, nextArg)
    if nextAct == ACT_WALKING then
        return set_mario_action(m, ACT_ZONIC_WALKING, 0)
    end
    if nextAct == ACT_CROUCH_SLIDE then
        return set_mario_action(m, ACT_ZONIC_ROLL, 0)
    end
    if nextAct == ACT_PUNCHING and nextArg == 9 then
        return set_mario_action(m, ACT_ZONIC_ROLL, 1)
    end
    if nextAct == ACT_STEEP_JUMP or nextAct == ACT_JUMP then
        return set_mario_action(m, ACT_ZONIC_JUMP, 0)
    end
    if nextAct == ACT_GROUND_POUND then
        return set_mario_action(m, ACT_ZONIC_SLAM, 0)
    end
    if nextAct == ACT_GROUND_POUND_LAND then
        return set_mario_action(m, ACT_ZONIC_SLAM_LAND, 0)
    end
    if nextAct & ACT_FLAG_BUTT_OR_STOMACH_SLIDE ~= 0 or nextAct == ACT_BUTT_SLIDE then
        m.actionTimer = 0
        return set_mario_action(m, ACT_ZONIC_ROLL, 0)
    end
    if nextAct == ACT_SOFT_BONK or nextAct == ACT_BACKWARD_AIR_KB then
        m.actionTimer = 0
        return set_mario_action(m, ACT_ZONIC_WALL_CLING, 0)
    end
    if nextAct == ACT_WALL_KICK_AIR then
        return set_mario_action(m, ACT_ZONIC_WALL_KICK, 0)
    end
    if nextAct == ACT_JUMP_KICK or nextAct == ACT_DIVE then
        return set_mario_action(m, ACT_ZONIC_KICK, 0)
    end

    if nextAct == ACT_JUMP_LAND or nextAct == ACT_JUMP_LAND_STOP or nextAct == ACT_FREEFALL_LAND or nextAct == ACT_FREEFALL_LAND_STOP then
        return set_mario_action(m, ACT_ZONIC_WALKING, 0)
    end
end

local function allow_water(m, water)
    if not water and (m.action & ACT_FLAG_RIDING_SHELL == 0) then return false end
end

---@param m MarioState
local function zonic_update(m)
    local e = gZonicStates[m.playerIndex]
    if e.wasUnderwater ~= is_underwater(m) then
        set_mario_particle_flags(m, PARTICLE_WATER_SPLASH, 0);
        if is_underwater(m) then
            m.vel.y = m.vel.x * 0.5
            m.vel.y = m.vel.y * 0.5
            m.vel.y = m.vel.z * 0.5
            e.prevYVel = math.min(m.vel.y, 0)
        else
            m.vel.y = math.clamp(m.vel.y * 2, 10, hardCap)
        end
        e.wasUnderwater = is_underwater(m)
    end
    m.forwardVel = math.clamp(m.forwardVel, -hardCap, hardCap)

    -- Half fall speed
    if is_underwater(m) then
        m.vel.y = math.lerp(m.vel.y, e.prevYVel, 0.5)
        e.prevYVel = m.vel.y
    end

    -- fuck fall damage
    m.peakHeight = m.pos.y
end

_G.charSelect.character_hook_moveset(CT_ZBSONIC, HOOK_BEFORE_SET_MARIO_ACTION, before_action)
_G.charSelect.character_hook_moveset(CT_ZBSONIC, HOOK_ALLOW_FORCE_WATER_ACTION, allow_water)
_G.charSelect.character_hook_moveset(CT_ZBSONIC, HOOK_MARIO_UPDATE, zonic_update)