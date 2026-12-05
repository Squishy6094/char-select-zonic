function lerp_s16(a, b, t)
    a = math.s16(math.round(a))
    b = math.s16(math.round(b))

    local delta = b - a

    if delta > 0x8000 then
        delta = delta - 0x10000
    elseif delta < -0x8000 then
        delta = delta + 0x10000
    end

    return math.s16(a + delta * t)
end

---@param m MarioState
function set_mario_xy_from_f_vel(m, fVel)
    fVel = fVel or m.forwardVel
    m.forwardVel = fVel
    m.vel.x = sins(m.faceAngle.y)*fVel
    m.vel.z = coss(m.faceAngle.y)*fVel
end