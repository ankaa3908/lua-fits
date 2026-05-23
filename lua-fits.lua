function load_FITS_header(file)
  local temp_file = io.open(file, "rb")
  if not temp_file then error("file " .. file .. " not found.") end
  local header = {}
  repeat
    local header_line = temp_file:read(80)
    if not header_line then break end
    if #header_line < 80 then break end

    -- string
    local key, value = header_line:match("([%u%-%d]+)%s*=%s*'([^']*)'")
    if not key then
      -- number or boolean
      key, value = header_line:match("([%u%-%d]+)%s*=%s*([^/]+)")
    end

    if key and value then
      value = sanitize_FITS_key(value)
      if value:match("^%s*$") then
        header[key] = nil
      else
        header[key] = parse_FITS_key(key, value)
      end
    end
  until header_line:sub(1, 3) == "END"
  local pos = temp_file:seek("cur")
  local data_offset = math.ceil(pos / 2880) * 2880
  temp_file:close()
  return header, data_offset
end

function parse_FITS_key(key, value)
  -- converts FITS standard status to a boolean
  if key == "SIMPLE" then
    if value == "T" then
      value = true
    else
      value = false
    end
    return value
  end
  -- converts numbers into proper integers
  local num = tonumber(value)
  if num then value = num end
  return value
end

function sanitize_FITS_key(value)
  value = value:match("^%s*(.-)%s*$") or value
  return value
end


function fits_open(file)
  local header, data_offset = load_FITS_header(file)
  local temp_file = io.open(file, "rb")
  if not temp_file then error("file " .. file .. " not found.") end
  temp_file:seek("set", data_offset)
  local npix_x, npix_y = header.NAXIS1, header.NAXIS2
  local bitpix = header.BITPIX
  local bytes_per_pixel = math.abs(bitpix) / 8
  local bscale, bzero = header.BSCALE or 1, header.BZERO or 0
  local data = {}
  for y=1, npix_y do
    data[y] = {}
    for x=1, npix_x do
      local raw_value = read_pixel_value(temp_file, bitpix, bytes_per_pixel)
      data[y][x] = pixel_value(raw_value, bscale, bzero)
    end
  end
  temp_file:close()
  return data
end

function read_pixel_value(file, bitpix, bytes_per_pixel)
  local byte = file:read(bytes_per_pixel)
  local raw_value = parse_pixel(bitpix, byte)
  return raw_value
end

function parse_pixel(bitpix, byte)
  if bitpix == 8 then
    return string.unpack("B", byte)
  elseif bitpix == 16 then
    return string.unpack(">i2", byte)
  elseif bitpix == 32 then
    return string.unpack(">i4", byte)
  elseif bitpix == -32 then
    return string.unpack(">f", byte)
  elseif bitpix == -64 then
    return string.unpack(">d", byte)
  end
end

function pixel_value(raw_value, bscale, bzero)
  return raw_value * bscale + bzero
end

function fits_mean(data)
  local sum = 0
  local count = 0
  for y=1, #data do
    for x=1, #data[y] do
      sum = sum + data[y][x]
      count = count + 1
    end
  end
  return sum / count
end

function fits_std(data)
  local mean = fits_mean(data)
  local sum_sq_diff = 0
  local count = 0
  for y=1, #data do
    for x=1, #data[y] do
      local diff = data[y][x] - mean
      sum_sq_diff = sum_sq_diff + diff * diff
      count = count + 1
    end
  end
  return math.sqrt(sum_sq_diff / count)
end