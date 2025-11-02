## Overview

This pull request introduces a complete decentralized crowdfunding platform built on the Stacks blockchain. The platform enables transparent, trustless crowdfunding campaigns with automated fund management and refund mechanisms.

## What's New

### Campaign Manager Contract (`campaign-manager.clar`)

A comprehensive smart contract (251 lines) that handles all aspects of crowdfunding campaigns:

**Core Features:**
- **Campaign Creation**: Users can create campaigns with customizable funding goals and deadlines (up to 1 year)
- **Contribution System**: Backers can contribute STX tokens with full tracking of individual contributions
- **Automated Refunds**: Failed campaigns automatically refund all contributors
- **Fund Claims**: Successful campaigns allow creators to claim collected funds
- **Campaign Cancellation**: Creators can cancel active campaigns before deadlines

**Data Structures:**
- Campaign records storing creator, title, description, goal, deadline, and status
- Contribution tracking per user per campaign
- Refund status management

**Security Features:**
- Validation of campaign parameters (positive goals, reasonable deadlines)
- Time-based access controls for fund claims and refunds
- Creator-only administrative functions
- Prevention of double-claims and double-refunds

## Technical Implementation

### Read-Only Functions
- `get-campaign`: Retrieve campaign details
- `get-contribution`: Check individual contribution amounts
- `is-campaign-successful`: Verify if funding goal was met
- `is-campaign-ended`: Check if deadline has passed
- `get-campaign-status`: Get comprehensive campaign state
- `can-claim-funds`: Validate fund claim eligibility
- `can-claim-refund`: Validate refund eligibility

### Public Functions
- `create-campaign`: Initialize new crowdfunding campaigns
- `contribute`: Add funds to active campaigns
- `claim-funds`: Withdraw funds from successful campaigns (creator only)
- `claim-refund`: Withdraw contributions from failed campaigns (backers only)
- `cancel-campaign`: Deactivate campaigns early (creator only)

## Use Cases

This platform supports various crowdfunding scenarios:
- Product development and launches
- Creative projects (art, music, film)
- Open source software development
- Community initiatives
- Research funding
- Social causes

## Testing

The contract passes all Clarinet syntax checks with only standard warnings about input validation (expected for public-facing functions).

## Configuration

Updated `Clarinet.toml` to include the campaign-manager contract with appropriate settings for development, testnet, and mainnet deployments.
