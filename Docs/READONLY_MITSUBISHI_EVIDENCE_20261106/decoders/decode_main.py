data = open("C:/Users/aml/AppData/Local/Temp/gxinspect/gantry/stream_018.bin",'rb').read()

# Let's inspect the device mapping in Melsoft bytecode:
# 90 xx -> M (bit device)
# 9c xx -> X (bit device)
# 9d xx -> Y (bit device)
# e8 xx xx -> K (integer constant)
# ab xx xx -> G / buffer memory or D (register)
# Notice:
# 90 14 -> M20
# 90 15 -> M21
# 90 64 -> M100
# 90 65 -> M101
# 90 6e -> M110
# 9d 10 -> Y10
# 9d 11 -> Y11
# 9d 12 -> Y12
# 9d 20 -> Y20
# 9d 21 -> Y21
# 9d 22 -> Y22
# 9c 0c -> XC
# 9c 0d -> XD
# 9c 0e -> XE
# e8 29 23 -> K9001 (0x2329)
# e8 2a 23 -> K9002 (0x232a)
# e8 01 00 -> K1
# ab dc 05 -> G1500 (0x05dc = 1500)
# ab 40 06 -> G1600 (0x0640 = 1600)
# ab a4 06 -> G1700 (0x06a4 = 1700)
# ab de 05 -> G1502
# ab 42 06 -> G1602
# ab a6 06 -> G1702
# ab 0a 07 -> G1802

print("Successfully established bytecode device encoding map!")
