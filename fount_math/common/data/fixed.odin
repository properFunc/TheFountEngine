package common_data

// Signed raw units with 16 fractional bits
Q16 :: distinct i32

// Signed raw units with 32 fractional bits
Q32 :: distinct i64

Q16x4 :: #simd[4]Q16
Q32x4 :: #simd[4]Q32
