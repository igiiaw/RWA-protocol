// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

contract MockAggregatorV3 {
    uint8   public immutable decimals;
    string  public description;
    int256  private _answer;
    uint256 private _updatedAt;
    uint80  private _roundId = 1;
    uint80  private _answeredInRound = 1;

    constructor(uint8 dec, string memory desc) {
        decimals = dec;
        description = desc;
        _updatedAt = block.timestamp;
    }

    function setAnswer(int256 ans) external {
        _answer = ans;
        _updatedAt = block.timestamp;
        unchecked { _roundId++; _answeredInRound = _roundId; }
    }

    function setStaleness(uint256 secondsStale) external {
        _updatedAt = block.timestamp - secondsStale;
    }

    function setIncomplete() external { _updatedAt = 0; }
    function setStaleRound() external { _answeredInRound = _roundId - 1; }

    function latestRoundData()
        external
        view
        returns (uint80, int256, uint256, uint256, uint80)
    {
        return (_roundId, _answer, _updatedAt, _updatedAt, _answeredInRound);
    }
}
