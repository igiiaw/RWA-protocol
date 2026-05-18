// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// @notice Mock Chainlink L2 sequencer uptime feed. answer=0 up, answer=1 down.
contract MockSequencerFeed {
    uint8   public constant decimals = 0;
    string  public constant description = "Mock L2 Sequencer Uptime";
    int256  private _answer;
    uint256 private _startedAt;
    uint80  private _roundId = 1;
    uint80  private _answeredInRound = 1;

    function setUp(bool up) external {
        _answer = up ? int256(0) : int256(1);
        _startedAt = block.timestamp;
        unchecked { _roundId++; _answeredInRound = _roundId; }
    }

    function setStartedAt(uint256 t) external { _startedAt = t; }
    function setIncomplete() external { _startedAt = 0; }
    function setStaleRound() external { _answeredInRound = _roundId - 1; }

    function latestRoundData()
        external view returns (uint80, int256, uint256, uint256, uint80)
    {
        return (_roundId, _answer, _startedAt, _startedAt, _answeredInRound);
    }
}
