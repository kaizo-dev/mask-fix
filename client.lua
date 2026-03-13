---@class HeadBlendData
---@field shapeFirst integer
---@field shapeSecond integer
---@field shapeThird integer
---@field skinFirst integer
---@field skinSecond integer
---@field skinThird integer
---@field shapeMix number
---@field skinMix number
---@field thirdMix number

local TICK_INTERVAL = 250
local SHRINK_HEAD_TIMEOUT = 5000

-- Freemode model definitions
local freemodeModels = {
  [GetHashKey('mp_m_freemode_01')] = 'mp_m_freemode_01',
  [GetHashKey('mp_f_freemode_01')] = 'mp_f_freemode_01'
}

-- Saved player customization data
local playerBlendData = nil
local playerFaceFeatures = nil

---Check if model is a freemode character
---@param modelHash integer
---@return boolean
function isFreemodeModel(modelHash)
  return freemodeModels[modelHash] ~= nil
end

---Get head blend data from a ped
---@param ped integer
---@return HeadBlendData
function getHeadBlendData(ped)
  local shapeFirst = Citizen.PointerValueIntInitialized(0)
  local shapeSecond = Citizen.PointerValueIntInitialized(0)
  local shapeThird = Citizen.PointerValueIntInitialized(0)
  local skinFirst = Citizen.PointerValueIntInitialized(0)
  local skinSecond = Citizen.PointerValueIntInitialized(0)
  local skinThird = Citizen.PointerValueIntInitialized(0)
  local shapeMix = Citizen.PointerValueFloatInitialized(0)
  local skinMix = Citizen.PointerValueFloatInitialized(0)
  local thirdMix = Citizen.PointerValueFloatInitialized(0)

  Citizen.InvokeNative(0x2746BD9D88C5C5D0, ped, shapeFirst, shapeSecond, shapeThird, skinFirst, skinSecond, skinThird, shapeMix, skinMix, thirdMix)

  return {
    shapeFirst = Citizen.GetPointerValueInt(shapeFirst),
    shapeSecond = Citizen.GetPointerValueInt(shapeSecond),
    shapeThird = Citizen.GetPointerValueInt(shapeThird),
    skinFirst = Citizen.GetPointerValueInt(skinFirst),
    skinSecond = Citizen.GetPointerValueInt(skinSecond),
    skinThird = Citizen.GetPointerValueInt(skinThird),
    shapeMix = Citizen.GetPointerValueFloat(shapeMix),
    skinMix = Citizen.GetPointerValueFloat(skinMix),
    thirdMix = Citizen.GetPointerValueFloat(thirdMix)
  }
end

---Restore saved head blend data
---@param ped integer
function restoreBlendData(ped)
  if not playerBlendData then return end

  local blendData = playerBlendData
  SetPedHeadBlendData(ped,
    blendData.shapeFirst, blendData.shapeSecond, blendData.shapeThird,
    blendData.skinFirst, blendData.skinSecond, blendData.skinThird,
    blendData.shapeMix, blendData.skinMix, blendData.thirdMix,
    false
  )
end

---Restore saved face features
---@param ped integer
function restoreFaceFeatures(ped)
  if not playerFaceFeatures then return end

  for i = 0, 19 do
    SetPedFaceFeature(ped, i, playerFaceFeatures[i] or 0.0)
  end
end

---Shrink all face features to 0.0
---@param ped integer
function shrinkFaceFeatures(ped)
  local timeout = GetGameTimer() + SHRINK_HEAD_TIMEOUT
  repeat Wait(0) until HasPedHeadBlendFinished(ped) or GetGameTimer() > timeout

  if not playerFaceFeatures then
    playerFaceFeatures = {}
  end

  for i = 0, 19 do
    if not playerFaceFeatures[i] then
      playerFaceFeatures[i] = GetPedFaceFeature(ped, i)
    end
    SetPedFaceFeature(ped, i, 0.0)
  end
end

---Shrink ped head for mask fitting
---@param ped integer
---@param pedModelHash integer
function shrinkHead(ped, pedModelHash)
  local shapeId = freemodeModels[pedModelHash] == 'mp_m_freemode_01' and 0 or 21

  SetPedHeadBlendData(ped,
    shapeId, 0, 0,
    playerBlendData.skinFirst, playerBlendData.skinSecond, playerBlendData.skinThird,
    0.0, playerBlendData.skinMix, 0.0,
    false
  )
end

---Process mask and face adjustments
---@param ped integer
---@param pedModelHash integer
function processMask(ped, pedModelHash)
  local maskSlot = 1 -- Head slot for masks
  local currentMaskDrawable = GetPedDrawableVariation(ped, maskSlot)

  if currentMaskDrawable == 0 then
    -- No mask equipped, restore original appearance
    if playerBlendData then
      restoreBlendData(ped)
      playerBlendData = nil
    end
    if playerFaceFeatures then
      restoreFaceFeatures(ped)
      playerFaceFeatures = nil
    end
    return
  end

  local currentMaskTexture = GetPedTextureVariation(ped, maskSlot)
  local maskHash = GetHashNameForComponent(ped, maskSlot, currentMaskDrawable, currentMaskTexture)

  -- Validate mask hash
  if maskHash == 0 then return end

  -- Get current head blend data
  local headBlendData = getHeadBlendData(ped)

  -- Check for restriction tags
  local hasShrinkHeadTag = DoesShopPedApparelHaveRestrictionTag(maskHash, GetHashKey('SHRINK_HEAD'), 0)
  local hasHatTag = DoesShopPedApparelHaveRestrictionTag(maskHash, GetHashKey('HAT'), 0)
  local hasEarPieceTag = DoesShopPedApparelHaveRestrictionTag(maskHash, GetHashKey('EAR_PIECE'), 0)

  -- Handle head shrinking for specific masks
  if hasShrinkHeadTag or currentMaskDrawable == 108 or currentMaskDrawable == 30 then
    if not playerBlendData then
      playerBlendData = headBlendData
    end
    shrinkHead(ped, pedModelHash)
  elseif playerBlendData then
    restoreBlendData(ped)
    playerBlendData = nil
  end

  -- Handle face feature shrinking
  local shouldShrinkFace = not hasHatTag
    and not hasEarPieceTag
    and currentMaskDrawable ~= 11
    and currentMaskDrawable ~= 114
    and currentMaskDrawable ~= 145
    and currentMaskDrawable ~= 148

  if shouldShrinkFace then
    if not playerFaceFeatures then
      playerFaceFeatures = {}
    end
    shrinkFaceFeatures(ped)
  elseif playerFaceFeatures then
    restoreFaceFeatures(ped)
    playerFaceFeatures = nil
  end
end

---Main update function
function updatePlayerAppearance()
  local ped = PlayerPedId()

  -- Validate ped
  if not DoesEntityExist(ped) then return end

  local pedModelHash = GetEntityModel(ped)

  -- Only process freemode characters
  if not isFreemodeModel(pedModelHash) then return end

  processMask(ped, pedModelHash)
end

---Main thread loop
CreateThread(function()
  while true do
    Wait(TICK_INTERVAL)
    local success, error = pcall(updatePlayerAppearance)
    if not success then
      print('^0[^1MASKFIX^0] Error: ' .. tostring(error) .. '^7')
    end
  end
end)
