///|
#borrow(path)
extern "c" fn serial_open(
  path : Bytes,
  baud : Int32,
  parity : Int32,
  stops : Int32,
) -> Int64 = "moonedge_serial_open"

///|
extern "c" fn serial_close(handle : Int64) -> Unit = "moonedge_serial_close"

///|
extern "c" fn serial_purge(handle : Int64) -> Int32 = "moonedge_serial_purge"

///|
#borrow(data)
extern "c" fn serial_read(
  handle : Int64,
  data : FixedArray[Byte],
  size : Int32,
) -> Int32 = "moonedge_serial_read"

///|
#borrow(data)
extern "c" fn serial_write(
  handle : Int64,
  data : Bytes,
  offset : Int32,
  size : Int32,
) -> Int32 = "moonedge_serial_write"

///|
pub(all) enum Parity {
  NoneParity
  Even
  Odd
}

///|
pub struct Rtu {
  device_id : String
  port : String
  request : @modbus.Request
  fields : Array[@modbus.Field]
  baud : Int32
  parity : Parity
  stops : Int32
  timeout_ms : Int32
  pause_ms : Int32
  mut handle : Int64?
  mut sequence : Int64
}

///|
pub fn Rtu::new(
  id : String,
  port : String,
  request : @modbus.Request,
  fields : Array[@modbus.Field],
  baud~ : Int32 = 19200,
  parity~ : Parity = Even,
  stop_bits~ : Int32 = 1,
  timeout_ms~ : Int32 = 1000,
  interval_ms~ : Int32 = 1000,
) -> Rtu raise {
  validate(request)
  request.validate_fields(fields)
  let com = port.has_prefix("COM") &&
    port.length() >= 4 &&
    port.length() <= 9 &&
    port[3] != '0' &&
    port[3:].iter().all(c => c >= '0' && c <= '9')
  if id.is_empty() ||
    id.length() > 128 ||
    port.length() > 255 ||
    port.contains("\u0000") ||
    !(com || port.has_prefix("/dev/")) ||
    (stop_bits != 1 && stop_bits != 2) ||
    ![1200, 2400, 4800, 9600, 19200, 38400, 57600, 115200].contains(baud) ||
    timeout_ms < 25 ||
    timeout_ms > 60000 ||
    interval_ms < 1 ||
    interval_ms > 60000 {
    raise @model.Configuration("invalid Modbus RTU serial settings")
  }
  // Use 12 bits so the computed 3.5-character gap covers every supported format.
  let gap = if baud > 19200 { 2 } else { (42000 + baud - 1) / baud }
  {
    device_id: id,
    port,
    request,
    fields: fields.copy(),
    baud,
    parity,
    stops: stop_bits,
    timeout_ms,
    pause_ms: interval_ms.max(gap),
    handle: None,
    sequence: 0L,
  }
}

///|
pub extend Rtu with @adapter.Adapter::{id, connect, next, close}

///|
pub impl @adapter.Adapter for Rtu with fn id(self) {
  self.device_id
}

///|
pub impl @adapter.Adapter for Rtu with fn close(self) {
  if self.handle is Some(handle) {
    serial_close(handle)
  }
  self.handle = None
}

///|
pub impl @adapter.Adapter for Rtu with fn connect(self) {
  self.close()
  let parity = match self.parity {
    NoneParity => 0
    Even => 1
    Odd => 2
  }
  let handle = serial_open(
    @utf8.encode(self.port[:]),
    self.baud,
    parity,
    self.stops,
  )
  if handle == -1L {
    raise @model.Protocol("could not open or configure Modbus RTU port")
  }
  self.handle = Some(handle)
}

///|
async fn read_bytes(handle : Int64, count : Int32) -> Bytes {
  let scratch = FixedArray::make(count, b'\x00')
  let data : Array[Byte] = []
  while data.length() < count {
    let remaining = count - data.length()
    let n = serial_read(handle, scratch, remaining)
    if n < 0 || n > remaining {
      raise @model.Protocol("Modbus RTU serial read failed")
    }
    for i in 0..<n {
      data.push(scratch[i])
    }
    if n == 0 {
      @async.sleep(1)
    }
  }
  Bytes::from_array(data)
}

///|
async fn Rtu::exchange(self : Rtu) -> Array[Int32] {
  guard self.handle is Some(handle) else { raise @model.Closed }
  errdefer self.close()
  @async.sleep(self.pause_ms)
  if serial_purge(handle) != 0 {
    raise @model.Protocol("Modbus RTU buffer reset failed")
  }
  let outgoing = encode(self.request)
  @async.with_timeout(self.timeout_ms, () => {
    let mut sent = 0
    while sent < outgoing.length() {
      let remaining = outgoing.length() - sent
      let written = serial_write(handle, outgoing, sent, remaining)
      if written < 0 || written > remaining {
        raise @model.Protocol("Modbus RTU serial write failed")
      }
      if written == 0 {
        @async.sleep(1)
      }
      sent += written
    }
    let head = read_bytes(handle, 3)
    let function = head[1].to_int()
    if head[0].to_int() != self.request.unit {
      raise @model.Protocol("unexpected Modbus RTU unit")
    }
    let tail_size = if function == (self.request.function | 128) {
      2
    } else if function == self.request.function &&
      head[2].to_int() == self.request.count * 2 {
      head[2].to_int() + 2
    } else {
      raise @model.Protocol("invalid Modbus RTU response header")
    }
    decode(self.request, head + read_bytes(handle, tail_size))
  })
}

///|
pub impl @adapter.Adapter for Rtu with fn next(self) {
  let registers = self.exchange()
  let event = try {
    let values : Map[String, @model.Value] = Map([])
    for field in self.fields {
      values[field.name] = @model.Number(@modbus.decode_field(field, registers))
    }
    @model.Event::new(
      self.device_id,
      @model.ModbusRtu,
      @async.now(),
      values,
      sequence=self.sequence + 1L,
    )
  } catch {
    @model.InvalidInput(_) => raise @adapter.RejectedReading
    error => raise error
  }
  self.sequence += 1L
  Some(event)
}
