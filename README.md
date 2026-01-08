A simple Clarity smart contract that lets alumni abroad fund school projects transparently and vote digitally on releasing funds. Funds are held in-contract until a proposal is approved by alumni votes; otherwise contributors can withdraw refunds.

## Core concepts
- Proposals: A project request created by a proposer, with a beneficiary (school wallet), funding goal, title, and description.
- Contributions: Alumni and supporters send STX to a specific proposal. Contributions are recorded per contributor.
- Voting: Only approved alumni can vote. Voting power equals the contributor’s STX contributed to that proposal.
- Finalization: After the voting period, anyone can finalize. If the approval threshold (quorum) is met and approvals outweigh rejections, the contract releases funds to the beneficiary; otherwise contributors can withdraw refunds.

## Properties
- No cross-contract calls or traits.
- Uses native STX transfers only.
- Transparent on-chain state for proposals, votes, and contributions.
- Admin can curate alumni list and adjust quorum and voting window.

## Roles
- Admin (school council): sets quorum, voting period, and alumni eligibility.
- Proposers: create funding proposals for school projects.
- Alumni: contribute and vote.

## Parameters
- Quorum: percentage (0-100) of total contributed STX that must approve to release funds.
- Voting period: number of blocks after which a proposal can be finalized.

## Lifecycle
1. Admin adds alumni addresses.
2. Proposer submits proposal with beneficiary and goal.
3. Contributors fund proposal (STX locked in contract).
4. Alumni vote approve or reject. Voting weight = contributor’s STX amount.
5. After deadline, anyone calls finalize. If passed, contract pays beneficiary and locks the proposal as approved; else contributors can withdraw refunds.

## Development
- Create project
  - echo "y" | clarinet new alumni-funding-dao
- Create contract
  - clarinet contract new alumni-dao
- Check contracts
  - clarinet check

## Testing locally
- Start a Devnet or use Clarinet console for interactive calls.
- Use the generated tests or write your own in `tests/`.

## Deployment notes
- Review quorum and voting period defaults.
- Set the admin after deployment if needed.

## Files
- contracts/alumni-dao.clar: main smart contract (no traits, no external calls).
- Clarinet.toml and package.json: project configuration.
- docs/: PR and commit text artifacts.
