/*
 * Sequential Memory Access Test Program
 *
 * This C program demonstrates the type of memory access patterns that
 * benefit from stride prediction. It performs sequential array accesses
 * that should show significant performance improvement with the
 * prediction system.
 */

#include <stdint.h>

// Test array size (should fit in test memory)
#define ARRAY_SIZE 64

// Global array for testing
volatile uint32_t test_array[ARRAY_SIZE] __attribute__((aligned(4)));

// Function to initialize the test array
void init_array(void) {
    for (int i = 0; i < ARRAY_SIZE; i++) {
        test_array[i] = i * 2 + 1000;
    }
}

// Sequential access test - should benefit from stride prediction
uint32_t sequential_sum(void) {
    uint32_t sum = 0;
    for (int i = 0; i < ARRAY_SIZE; i++) {
        sum += test_array[i];
    }
    return sum;
}

// Strided access test (every 2nd element) - should also benefit
uint32_t strided_sum(void) {
    uint32_t sum = 0;
    for (int i = 0; i < ARRAY_SIZE; i += 2) {
        sum += test_array[i];
    }
    return sum;
}

// Random access test - should NOT benefit from prediction
uint32_t random_sum(void) {
    uint32_t sum = 0;
    // Simple pseudo-random pattern
    uint32_t indices[] = {5, 23, 1, 45, 12, 38, 7, 29, 15, 41, 3, 27, 19, 51, 9, 33};
    for (int i = 0; i < 16; i++) {
        if (indices[i] < ARRAY_SIZE) {
            sum += test_array[indices[i]];
        }
    }
    return sum;
}

// Matrix multiplication test - should benefit from prediction
void matrix_multiply(void) {
    // Small 4x4 matrices
    volatile uint32_t a[4][4], b[4][4], c[4][4];

    // Initialize matrices
    for (int i = 0; i < 4; i++) {
        for (int j = 0; j < 4; j++) {
            a[i][j] = i + j;
            b[i][j] = i * j + 1;
            c[i][j] = 0;
        }
    }

    // Matrix multiplication with predictable access pattern
    for (int i = 0; i < 4; i++) {
        for (int j = 0; j < 4; j++) {
            for (int k = 0; k < 4; k++) {
                c[i][j] += a[i][k] * b[k][j];
            }
        }
    }
}

// Bubble sort test - sequential access pattern
void bubble_sort_test(void) {
    uint32_t temp_array[16];

    // Initialize with reverse order
    for (int i = 0; i < 16; i++) {
        temp_array[i] = 16 - i;
    }

    // Bubble sort
    for (int i = 0; i < 15; i++) {
        for (int j = 0; j < 15 - i; j++) {
            if (temp_array[j] > temp_array[j + 1]) {
                uint32_t temp = temp_array[j];
                temp_array[j] = temp_array[j + 1];
                temp_array[j + 1] = temp;
            }
        }
    }
}

// Main function with comprehensive memory access patterns
int main(void) {
    uint32_t result1, result2, result3;

    // Initialize test data
    init_array();

    // Test 1: Sequential access (should show best improvement)
    result1 = sequential_sum();
    result1 = sequential_sum(); // Run twice to train predictor
    result1 = sequential_sum();

    // Test 2: Strided access (should show good improvement)
    result2 = strided_sum();
    result2 = strided_sum(); // Run twice to train predictor
    result2 = strided_sum();

    // Test 3: Random access (should show no improvement)
    result3 = random_sum();
    result3 = random_sum();
    result3 = random_sum();

    // Test 4: Matrix operations (should show improvement)
    matrix_multiply();
    matrix_multiply();

    // Test 5: Sorting (mixed access pattern)
    bubble_sort_test();
    bubble_sort_test();

    // Additional sequential passes to maximize prediction benefits
    for (int pass = 0; pass < 8; pass++) {
        result1 += sequential_sum();
        result2 += strided_sum();
    }

    // Prevent optimization from removing the calculations
    volatile uint32_t final_result = result1 + result2 + result3;

    return 0;
}

// Assembly startup code for bare metal execution
__attribute__((section(".text.start")))
__attribute__((naked))
void _start(void) {
    asm volatile (
        "li sp, 0x3000\n"      // Set stack pointer
        "call main\n"          // Call main function
        "1: j 1b\n"           // Infinite loop when done
    );
}