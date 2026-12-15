# Valid/ready handshakes

**1. What counts as a transfer?** When both the valid and ready signals are high at a rising edge, at which point the receiver accepts the data offered by the sender, and the sender can move on.

**2. What happens during a stall?** A stall happens when the receiver's ready is low. During this time, if the sender's valid signal is asserted, it must remain high and the data must remain constant until a transfer occurs.

**3. Who is allowed to wait?** The receiver is allowed to wait for the sender's valid signal, however the sender must always assert its valid signal when it has data ready to send. If both of them wait for each other, both the valid and ready signals stay low forever.

### Semantics

| valid | ready | what happens | sender next | receiver learns |
| --- | --- | --- | --- | --- |
0 | 0 | idle | nothing, data is don't-care | nothing |
0 | 1 | idle, no valid data | nothing, but it may assert valid at any time once it has valid data | nothing since there is no valid data |
1 | 0 | stall, receiver not ready | sender holds valid bit and data steady until receiver is ready | data is available |
1 | 1 | data transfer happens | sender offers next piece of data or deasserts valid | receiver accepts valid data on the clock edge |
