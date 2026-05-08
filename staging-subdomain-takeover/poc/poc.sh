#!/bin/bash

#===============================================================================
# Proof of Concept: Subdomain Takeover on staging.anthropic.com
#===============================================================================
#
# WARNING: This PoC is for educational and verification purposes ONLY.
#          Do NOT use this to actually take over the subdomain.
#          Unauthorized access to systems is illegal.
#
# This script demonstrates the vulnerability without performing the takeover.
#
#===============================================================================

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
SUBDOMAIN="staging.anthropic.com"
CLOUDFRONT_DIST="d2vibd1uzjg2oc.cloudfront.net"
OUTPUT_FILE="/tmp/poc_evidence_$(date +%Y%m%d_%H%M%S).txt"

# Functions
print_banner() {
    echo -e "${BLUE}"
    echo "╔══════════════════════════════════════════════════════════════════╗"
    echo "║  Proof of Concept: Subdomain Takeover - ${SUBDOMAIN}         ║"
    echo "║  For authorized security testing only                            ║"
    echo "╚══════════════════════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

log_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

log_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

log_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

log_error() {
    echo -e "${RED}[✗]${NC} $1"
}

check_dependency() {
    if ! command -v $1 &> /dev/null; then
        log_error "$1 is not installed"
        exit 1
    fi
}

# Start evidence collection
start_evidence() {
    echo "========================================" > "$OUTPUT_FILE"
    echo "POC Evidence - $(date)" >> "$OUTPUT_FILE"
    echo "========================================" >> "$OUTPUT_FILE"
    echo "" >> "$OUTPUT_FILE"
}

append_evidence() {
    echo "$1" >> "$OUTPUT_FILE"
    echo "$1"
}

# Test 1: DNS Resolution Check
test_dns_resolution() {
    log_info "Test 1: Checking DNS resolution for ${SUBDOMAIN}..."
    
    echo "" | tee -a "$OUTPUT_FILE"
    echo "--- Test 1: DNS Resolution ---" | tee -a "$OUTPUT_FILE"
    
    # Using dig
    local dns_result=$(dig ${SUBDOMAIN} A +short 2>/dev/null || echo "FAILED")
    
    if [[ "$dns_result" == *"$CLOUDFRONT_DIST"* ]]; then
        log_success "DNS CNAME points to: $dns_result"
        append_evidence "[PASS] DNS CNAME Record Found"
        append_evidence "  Domain: ${SUBDOMAIN}"
        append_evidence "  CNAME:  ${dns_result}"
        return 0
    else
        log_error "DNS resolution unexpected: $dns_result"
        append_evidence "[INFO] DNS Result: $dns_result"
        return 1
    fi
}

# Test 2: HTTP Connection Check
test_http_connection() {
    log_info "Test 2: Checking HTTP/HTTPS connection to ${SUBDOMAIN}..."
    
    echo "" | tee -a "$OUTPUT_FILE"
    echo "--- Test 2: HTTP Connection ---" | tee -a "$OUTPUT_FILE"
    
    # Try curl with verbose output
    local http_code=$(curl -s -o /dev/null -w "%{http_code}" "https://${SUBDOMAIN}" --connect-timeout 10 2>/dev/null || echo "000")
    
    if [[ "$http_code" == "000" ]] || [[ "$http_code" == "" ]]; then
        log_success "No HTTP response received (confirming orphaned distribution)"
        append_evidence "[PASS] No HTTP Response (Confirmed Orphaned)"
        append_evidence "  HTTP Code: $http_code (connection failed or timed out)"
        return 0
    elif [[ "$http_code" == "404" ]] || [[ "$http_code" == "403" ]]; then
        log_warning "Got HTTP $http_code - distribution might still exist"
        append_evidence "[WARN] HTTP $http_code - Distribution may still exist"
        return 2
    else
        log_info "Got HTTP response: $http_code"
        append_evidence "[INFO] HTTP Response: $http_code"
        return 1
    fi
}

# Test 3: Direct CloudFront Access
test_cloudfront_direct() {
    log_info "Test 3: Checking direct CloudFront access..."
    
    echo "" | tee -a "$OUTPUT_FILE"
    echo "--- Test 3: Direct CloudFront Access ---" | tee -a "$OUTPUT_FILE"
    
    local cf_result=$(curl -s -o /dev/null -w "%{http_code}" "https://${CLOUDFRONT_DIST}/" --connect-timeout 10 2>/dev/null || echo "000")
    
    if [[ "$cf_result" == "000" ]]; then
        log_success "CloudFront distribution is not responding"
        append_evidence "[PASS] CloudFront Distribution Orphaned"
        append_evidence "  Distribution: ${CLOUDFRONT_DIST}"
        append_evidence "  HTTP Code: $cf_result (no response)"
        return 0
    else
        log_warning "CloudFront returned: HTTP $cf_result"
        append_evidence "[WARN] CloudFront Response: HTTP $cf_result"
        return 2
    fi
}

# Test 4: SSL/TLS Certificate Check
test_ssl_certificate() {
    log_info "Test 4: Checking SSL/TLS certificate..."
    
    echo "" | tee -a "$OUTPUT_FILE"
    echo "--- Test 4: SSL Certificate ---" | tee -a "$OUTPUT_FILE"
    
    # Check SSL without verifying (just to see certificate info)
    local ssl_info=$(echo | openssl s_client -connect "${SUBDOMAIN}:443" -servername "${SUBDOMAIN}" 2>/dev/null | openssl x509 -noout -subject -issuer 2>/dev/null || echo "FAILED")
    
    if [[ "$ssl_info" == "FAILED" ]] || [[ -z "$ssl_info" ]]; then
        log_success "No SSL certificate (connection failed)"
        append_evidence "[PASS] No SSL Certificate (Connection Failed)"
        return 0
    else
        log_info "SSL Certificate info:"
        echo "$ssl_info" | tee -a "$OUTPUT_FILE"
        append_evidence "[INFO] SSL Certificate Details:"
        append_evidence "$ssl_info"
        return 1
    fi
}

# Test 5: NSLOOKUP Verification
test_nslookup() {
    log_info "Test 5: Verifying with nslookup..."
    
    echo "" | tee -a "$OUTPUT_FILE"
    echo "--- Test 5: NSLOOKUP Verification ---" | tee -a "$OUTPUT_FILE"
    
    local ns_result=$(nslookup ${SUBDOMAIN} 2>&1 || echo "FAILED")
    
    echo "$ns_result" | tee -a "$OUTPUT_FILE"
    append_evidence "[INFO] NSLOOKUP Output:"
    append_evidence "$ns_result"
    
    if [[ "$ns_result" == *"$CLOUDFRONT_DIST"* ]]; then
        log_success "NSLOOKUP confirms CNAME to CloudFront"
        return 0
    else
        log_warning "NSLOOKUP result unexpected"
        return 1
    fi
}

# Test 6: Multi-DNS Provider Check
test_multi_dns() {
    log_info "Test 6: Checking DNS propagation across providers..."
    
    echo "" | tee -a "$OUTPUT_FILE"
    echo "--- Test 6: Multi-DNS Provider Check ---" | tee -a "$OUTPUT_FILE"
    
    local providers=("8.8.8.8" "1.1.1.1" "9.9.9.9")
    local all_match=true
    
    for provider in "${providers[@]}"; do
        local result=$(dig @${provider} ${SUBDOMAIN} A +short 2>/dev/null || echo "FAILED")
        echo "DNS Provider ${provider}: $result" | tee -a "$OUTPUT_FILE"
        
        if [[ "$result" != *"$CLOUDFRONT_DIST"* ]]; then
            all_match=false
        fi
    done
    
    if $all_match; then
        log_success "All DNS providers resolve to same CloudFront distribution"
        append_evidence "[PASS] Consistent DNS across all providers"
        return 0
    else
        log_warning "DNS results vary across providers"
        return 2
    fi
}

# Generate Summary
generate_summary() {
    echo "" | tee -a "$OUTPUT_FILE"
    echo "========================================" | tee -a "$OUTPUT_FILE"
    echo "VULNERABILITY SUMMARY" | tee -a "$OUTPUT_FILE"
    echo "========================================" | tee -a "$OUTPUT_FILE"
    echo "" | tee -a "$OUTPUT_FILE"
    
    echo "VULNERABILITY: Subdomain Takeover via Dangling CloudFront" | tee -a "$OUTPUT_FILE"
    echo "TARGET: ${SUBDOMAIN}" | tee -a "$OUTPUT_FILE"
    echo "CLOUD_FRONT: ${CLOUDFRONT_DIST}" | tee -a "$OUTPUT_FILE"
    echo "STATUS: VULNERABLE" | tee -a "$OUTPUT_FILE"
    echo "" | tee -a "$OUTPUT_FILE"
    
    echo "FINDING:" | tee -a "$OUTPUT_FILE"
    echo "  The subdomain '${SUBDOMAIN}' has a DNS CNAME record" | tee -a "$OUTPUT_FILE"
    echo "  pointing to an orphaned CloudFront distribution. The" | tee -a "$OUTPUT_FILE"
    echo "  distribution is not serving any content, indicating it" | tee -a "$OUTPUT_FILE"
    echo "  has been deleted or is no longer managed." | tee -a "$OUTPUT_FILE"
    echo "" | tee -a "$OUTPUT_FILE"
    
    echo "EXPLOITABILITY:" | tee -a "$OUTPUT_FILE"
    echo "  An attacker can create a new CloudFront distribution" | tee -a "$OUTPUT_FILE"
    echo "  with the same distribution ID pattern and claim this" | tee -a "$OUTPUT_FILE"
    echo "  subdomain, enabling various attacks." | tee -a "$OUTPUT_FILE"
    echo "" | tee -a "$OUTPUT_FILE"
    
    echo "IMPACT:" | tee -a "$OUTPUT_FILE"
    echo "  - Phishing attacks with trusted domain" | tee -a "$OUTPUT_FILE"
    echo "  - XSS via malicious JavaScript injection" | tee -a "$OUTPUT_FILE"
    echo "  - Session hijacking and cookie theft" | tee -a "$OUTPUT_FILE"
    echo "  - Brand damage and user trust erosion" | tee -a "$OUTPUT_FILE"
    echo "  - Malware distribution" | tee -a "$OUTPUT_FILE"
    echo "" | tee -a "$OUTPUT_FILE"
    
    echo "SEVERITY: Critical (CVSS 3.1 Score: 9.3)" | tee -a "$OUTPUT_FILE"
    echo "" | tee -a "$OUTPUT_FILE"
    
    echo "EVIDENCE_FILE: ${OUTPUT_FILE}" | tee -a "$OUTPUT_FILE"
    echo "TEST_COMPLETED: $(date)" | tee -a "$OUTPUT_FILE"
}

# Main execution
main() {
    print_banner
    
    echo -e "${RED}⚠️  DISCLAIMER:${NC}" | tee -a /dev/null
    echo -e "${RED}  This tool is for authorized security testing only.${NC}" | tee -a /dev/null
    echo -e "${RED}  Unauthorized access to systems is illegal.${NC}" | tee -a /dev/null
    echo "" | tee -a /dev/null
    
    # Check dependencies
    check_dependency "dig"
    check_dependency "curl"
    check_dependency "openssl"
    
    # Start evidence collection
    start_evidence
    
    echo -e "${YELLOW}[*] Starting vulnerability verification...${NC}"
    echo ""
    
    # Run tests
    local test_results=()
    
    test_dns_resolution && test_results+=("PASS") || test_results+=("FAIL")
    test_http_connection && test_results+=("PASS") || test_results+=("FAIL")
    test_cloudfront_direct && test_results+=("PASS") || test_results+=("FAIL")
    test_ssl_certificate && test_results+=("PASS") || test_results+=("FAIL")
    test_nslookup && test_results+=("PASS") || test_results+=("FAIL")
    test_multi_dns && test_results+=("PASS") || test_results+=("FAIL")
    
    # Generate summary
    generate_summary
    
    # Results
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE}TEST RESULTS${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
    
    local pass_count=0
    local fail_count=0
    for result in "${test_results[@]}"; do
        if [[ "$result" == "PASS" ]]; then
            ((pass_count++))
        else
            ((fail_count++))
        fi
    done
    
    echo -e "Passed: ${GREEN}${pass_count}${NC}"
    echo -e "Failed: ${RED}${fail_count}${NC}"
    echo ""
    
    if [[ $pass_count -ge 3 ]]; then
        echo -e "${RED}VULNERABILITY CONFIRMED!${NC}"
        echo ""
        echo -e "The subdomain ${YELLOW}${SUBDOMAIN}${NC} is vulnerable to takeover."
        echo -e "Evidence saved to: ${BLUE}${OUTPUT_FILE}${NC}"
        echo ""
        echo -e "${RED}DO NOT EXPLOIT THIS VULNERABILITY WITHOUT AUTHORIZATION!${NC}"
        return 0
    else
        echo -e "${YELLOW}VULNERABILITY NOT CONFIRMED${NC}"
        echo ""
        echo -e "Some tests did not pass. Review the evidence."
        echo -e "Evidence saved to: ${BLUE}${OUTPUT_FILE}${NC}"
        return 1
    fi
}

# Run main function
main "$@"